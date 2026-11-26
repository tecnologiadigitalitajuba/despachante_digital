const { initializeApp, getApps } = require("firebase-admin/app");
const { FieldValue, getFirestore } = require("firebase-admin/firestore");
const { getAuth } = require("firebase-admin/auth");
const { getMessaging } = require("firebase-admin/messaging");
const { logger } = require("firebase-functions");
const { onDocumentUpdated } = require("firebase-functions/v2/firestore");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { HttpsError, onCall } = require("firebase-functions/v2/https");
const {
  createDeliveryUpdate,
  isEligibleForDelivery,
} = require("./detran_automation");
const { createProcessNotification } = require("./process_notifications");
const {
  isPhoneMatch,
  isEmailMatch,
  isAccountMatch,
} = require("./request_claim");

if (getApps().length === 0) {
  initializeApp();
}

const db = getFirestore();
const messaging = getMessaging();

exports.claimServiceRequest = onCall(async (call) => {
  const uid = call.auth?.uid;
  const email = call.auth?.token?.email;
  const verifiedPhone = call.auth?.token?.phone_number;
  const signInProvider = call.auth?.token?.firebase?.sign_in_provider;
  const requestId = call.data?.requestId;

  if (!uid) {
    throw new HttpsError("unauthenticated", "Entre na sua conta para continuar.");
  }
  if (signInProvider === "anonymous") {
    throw new HttpsError(
      "failed-precondition",
      "Entre em uma conta cadastrada para associar o pedido.",
    );
  }
  if (
    typeof requestId !== "string" ||
    requestId.length < 20 ||
    requestId.length > 128
  ) {
    throw new HttpsError("invalid-argument", "Identificador do pedido inválido.");
  }

  const reference = db.collection("solicitacoes_servico").doc(requestId);
  const initialSnapshot = await reference.get();
  if (!initialSnapshot.exists) {
    throw new HttpsError("not-found", "Pedido não encontrado.");
  }
  const initialRequest = initialSnapshot.data();
  if (
    !isAccountMatch(initialRequest, verifiedPhone, email) &&
    initialRequest.ownerUid !== uid
  ) {
    throw new HttpsError(
      "permission-denied",
      "Os dados da sua conta não correspondem às informações deste pedido.",
    );
  }

  const previousOwnerUid = initialRequest.ownerUid;
  if (previousOwnerUid !== uid) {
    if (!previousOwnerUid) {
      throw new HttpsError(
        "failed-precondition",
        "Este pedido não pode ser associado automaticamente.",
      );
    }
    let previousOwner;
    try {
      previousOwner = await getAuth().getUser(previousOwnerUid);
    } catch (error) {
      logger.error("Não foi possível verificar o proprietário atual do pedido.", {
        requestId,
        error,
      });
      throw new HttpsError(
        "failed-precondition",
        "Não foi possível verificar a conta temporária deste pedido.",
      );
    }
    if (previousOwner.providerData.length !== 0) {
      throw new HttpsError(
        "permission-denied",
        "Este pedido já está associado a uma conta cadastrada.",
      );
    }
  }

  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(reference);
    if (!snapshot.exists) {
      throw new HttpsError("not-found", "Pedido não encontrado.");
    }
    const request = snapshot.data();
    if (
      !isAccountMatch(request, verifiedPhone, email) &&
      request.ownerUid !== uid
    ) {
      throw new HttpsError(
        "permission-denied",
        "Os dados da sua conta não correspondem às informações deste pedido.",
      );
    }
    if (request.ownerUid === uid) return;
    if (request.ownerUid !== previousOwnerUid) {
      throw new HttpsError(
        "aborted",
        "O pedido foi associado a outra conta. Atualize e tente novamente.",
      );
    }
    transaction.update(reference, {
      ownerUid: uid,
      clienteUid: uid,
      ownerEmail: call.auth.token.email || null,
      contaVinculadaEm: FieldValue.serverTimestamp(),
    });
  });

  return { success: true };
});

exports.notificarClienteAtualizacaoProcesso = onDocumentUpdated(
  "solicitacoes_servico/{requestId}",
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();
    const notification = createProcessNotification(before, after);
    const tokens = after.clientFcmTokens;
    if (!notification || !Array.isArray(tokens) || tokens.length === 0) return;

    const response = await messaging.sendEachForMulticast({
      tokens,
      notification: {
        title: notification.title,
        body: notification.body,
      },
      data: {
        type: notification.type,
        requestId: event.params.requestId,
      },
      android: {
        priority: "high",
        notification: { sound: "default" },
      },
      apns: { payload: { aps: { sound: "default" } } },
    });

    const invalidTokens = [];
    response.responses.forEach((result, index) => {
      if (
        !result.success &&
        [
          "messaging/invalid-registration-token",
          "messaging/registration-token-not-registered",
        ].includes(result.error?.code)
      ) {
        invalidTokens.push(tokens[index]);
      }
    });

    if (invalidTokens.length > 0) {
      await event.data.after.ref.update({
        clientFcmTokens: FieldValue.arrayRemove(...invalidTokens),
      });
    }

    logger.info("Notificação do processo enviada ao cliente.", {
      requestId: event.params.requestId,
      type: notification.type,
      successCount: response.successCount,
      failureCount: response.failureCount,
    });
  },
);

exports.entregarPrimeiroEmplacamentoAoDetran = onSchedule(
  {
    schedule: "0 13 * * 1-5",
    timeZone: "America/Sao_Paulo",
  },
  async () => {
    const pending = await db
      .collection("solicitacoes_servico")
      .where("detranAutomationReady", "==", true)
      .get();

    for (const candidate of pending.docs) {
      const delivered = await db.runTransaction(async (transaction) => {
        const snapshot = await transaction.get(candidate.ref);
        if (!snapshot.exists) return false;

        const request = snapshot.data();
        if (!isEligibleForDelivery(request)) return false;

        transaction.update(
          candidate.ref,
          createDeliveryUpdate(request, FieldValue.serverTimestamp()),
        );
        return true;
      });

      if (delivered) {
        logger.info("Processo entregue ao DETRAN automaticamente.", {
          requestId: candidate.id,
        });
      }
    }
  },
);
