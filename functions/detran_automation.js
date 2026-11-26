function isEligibleForDelivery(request) {
  if (
    request.detranAutomationReady !== true ||
    request.detranDeliveredAt != null
  ) {
    return false;
  }

  const serviceId = String(request.idServico || "").toLowerCase();
  const serviceTitle = String(
    request.servicoTitulo || request.nomeServico || "",
  ).toLowerCase();
  if (
    !serviceId.startsWith("1_emplacamento") &&
    !serviceTitle.includes("emplacamento")
  ) {
    return false;
  }

  const status = String(request.status || "").toLowerCase();
  const inspectionApproved =
    Array.isArray(request.etapas) &&
    request.etapas.some(
      (stage) =>
        String(stage.titulo || "").toLowerCase().includes("vistoria") &&
        stage.concluida === true,
    );
  return (
    inspectionApproved &&
    !status.includes("entregue ao detran") &&
    ![
      "vistoria reprovada",
      "concluído",
      "concluido",
      "finalizado",
    ].some((marker) => status.includes(marker))
  );
}

function createDeliveryUpdate(request, serverTimestamp) {
  const stages = Array.isArray(request.etapas) ? request.etapas : [];
  let foundDetran = false;
  const updatedStages = stages.map((stage) => {
    if (!String(stage.titulo || "").toLowerCase().includes("detran")) {
      return stage;
    }
    foundDetran = true;
    return {
      ...stage,
      descricao: "Processo entregue automaticamente ao DETRAN.",
      dataHora: "Entregue às 13h",
      concluida: true,
      atual: false,
    };
  });

  if (!foundDetran) {
    updatedStages.push({
      titulo: "DETRAN",
      descricao: "Processo entregue automaticamente ao DETRAN.",
      dataHora: "Entregue às 13h",
      concluida: true,
      atual: false,
    });
  }

  return {
    status: "Entregue ao DETRAN",
    observacaoPendencia:
      "Processo entregue automaticamente ao DETRAN em dia útil às 13h.",
    etapas: updatedStages,
    detranAutomationReady: false,
    detranDeliveredAt: serverTimestamp,
  };
}

module.exports = { createDeliveryUpdate, isEligibleForDelivery };
