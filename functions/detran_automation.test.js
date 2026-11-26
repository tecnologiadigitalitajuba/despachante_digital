const assert = require("node:assert/strict");
const test = require("node:test");
const {
  createDeliveryUpdate,
  isEligibleForDelivery,
} = require("./detran_automation");

const readyRequest = {
  idServico: "1_emplacamento_pf",
  status: "Aguardando envio ao DETRAN",
  detranAutomationReady: true,
  detranDeliveredAt: null,
  etapas: [
    { titulo: "Vistoria", concluida: true },
    { titulo: "DETRAN", concluida: false, atual: true },
  ],
};

test("allows only ready first-registration requests", () => {
  assert.equal(isEligibleForDelivery(readyRequest), true);
  assert.equal(
    isEligibleForDelivery({ ...readyRequest, idServico: "transferencia" }),
    false,
  );
  assert.equal(
    isEligibleForDelivery({ ...readyRequest, detranAutomationReady: false }),
    false,
  );
  assert.equal(
    isEligibleForDelivery({
      ...readyRequest,
      status: "Vistoria Reprovada",
    }),
    false,
  );
  assert.equal(
    isEligibleForDelivery({
      ...readyRequest,
      detranDeliveredAt: new Date(),
    }),
    false,
  );
  assert.equal(
    isEligibleForDelivery({
      ...readyRequest,
      etapas: [{ titulo: "Vistoria", concluida: false }],
    }),
    false,
  );
});

test("marks the Detran stage delivered and preserves other stages", () => {
  const timestamp = { serverTimestamp: true };
  const update = createDeliveryUpdate(readyRequest, timestamp);

  assert.equal(update.status, "Entregue ao DETRAN");
  assert.equal(update.detranAutomationReady, false);
  assert.equal(update.detranDeliveredAt, timestamp);
  assert.deepEqual(update.etapas[0], readyRequest.etapas[0]);
  assert.equal(update.etapas[1].concluida, true);
  assert.equal(update.etapas[1].atual, false);
});
