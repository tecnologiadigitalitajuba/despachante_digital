function isFinalizedStatus(status) {
  const normalized = String(status || "").toLowerCase();
  return (
    normalized.includes("concluído") ||
    normalized.includes("concluido") ||
    normalized.includes("finalizado")
  );
}

function createProcessNotification(before, after) {
  const currentStatus = String(after.status || "").toLowerCase();
  const previousStatus = String(before.status || "").toLowerCase();
  if (
    currentStatus.includes("aprovado pelo detran") &&
    !previousStatus.includes("aprovado pelo detran")
  ) {
    return {
      type: "plate_approved",
      title: "Instalação de placa aprovada",
      body: "O DETRAN aprovou a instalação. Você já pode agendar a placa.",
    };
  }

  if (!isFinalizedStatus(before.status) && isFinalizedStatus(after.status)) {
    return {
      type: "process_completed",
      title: "Processo finalizado",
      body: "Seu processo foi concluído e os documentos estão disponíveis.",
    };
  }

  const previousObservation = String(before.observacaoPendencia || "").trim();
  const currentObservation = String(after.observacaoPendencia || "").trim();
  if (
    currentObservation &&
    currentObservation !== previousObservation &&
    !isFinalizedStatus(after.status)
  ) {
    return {
      type: "process_pending",
      title: "Pendência no processo",
      body: currentObservation,
    };
  }

  return null;
}

module.exports = { createProcessNotification };
