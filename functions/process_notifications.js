function isFinalizedStatus(status) {
  const normalized = String(status || "").toLowerCase();
  return (
    normalized.includes("concluído") ||
    normalized.includes("concluido") ||
    normalized.includes("finalizado")
  );
}

function createProcessNotification(before, after) {
  const previousVistoria = String(before.vistoriaAgendada || "").trim();
  const currentVistoria = String(after.vistoriaAgendada || "").trim();
  if (currentVistoria && currentVistoria !== previousVistoria && previousVistoria) {
    return {
      type: "vistoria_rescheduled",
      title: "Vistoria alterada",
      body: `A data e horário da vistoria foram alterados para ${currentVistoria}.`,
    };
  }

  const previousPlaca = String(before.placaAgendada || "").trim();
  const currentPlaca = String(after.placaAgendada || "").trim();
  if (currentPlaca && currentPlaca !== previousPlaca && previousPlaca) {
    return {
      type: "placa_rescheduled",
      title: "Instalação de placa alterada",
      body: `A data e horário da instalação da placa foram alterados para ${currentPlaca}.`,
    };
  }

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
