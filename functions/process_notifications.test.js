const assert = require("node:assert/strict");
const test = require("node:test");
const { createProcessNotification } = require("./process_notifications");

test("notifies the client when a new pending note is sent", () => {
  assert.deepEqual(
    createProcessNotification(
      { status: "Em andamento", observacaoPendencia: "" },
      {
        status: "Vistoria Reprovada",
        observacaoPendencia: "Regularizar os pneus.",
      },
    ),
    {
      type: "process_pending",
      title: "Pendência no processo",
      body: "Regularizar os pneus.",
    },
  );
});

test("notifies the client once when the process is finalized", () => {
  assert.deepEqual(
    createProcessNotification(
      { status: "CRLV Emitido", observacaoPendencia: "" },
      { status: "Concluído", observacaoPendencia: "Processo concluído." },
    ),
    {
      type: "process_completed",
      title: "Processo finalizado",
      body: "Seu processo foi concluído e os documentos estão disponíveis.",
    },
  );
  assert.equal(
    createProcessNotification(
      { status: "Concluído" },
      { status: "Concluído", observacaoPendencia: "Outra nota" },
    ),
    null,
  );
});

test("notifies the client when Detran approval opens plate scheduling", () => {
  assert.deepEqual(
    createProcessNotification(
      { status: "Entregue ao DETRAN" },
      {
        status: "Aprovado pelo DETRAN - agendar instalação",
        observacaoPendencia: "O cliente já pode agendar.",
      },
    ),
    {
      type: "plate_approved",
      title: "Instalação de placa aprovada",
      body: "O DETRAN aprovou a instalação. Você já pode agendar a placa.",
    },
  );
});

test("does not notify for unchanged or empty notes", () => {
  assert.equal(
    createProcessNotification(
      { status: "Em andamento", observacaoPendencia: "Analisando" },
      { status: "Em andamento", observacaoPendencia: "Analisando" },
    ),
    null,
  );
  assert.equal(
    createProcessNotification(
      { status: "Em andamento", observacaoPendencia: "" },
      { status: "Em andamento", observacaoPendencia: "  " },
    ),
    null,
  );
});

test("notifies when vistoria is rescheduled", () => {
  assert.deepEqual(
    createProcessNotification(
      { vistoriaAgendada: "10/11/2026 às 10:00" },
      { vistoriaAgendada: "12/11/2026 às 14:00" },
    ),
    {
      type: "vistoria_rescheduled",
      title: "Vistoria alterada",
      body: "A data e horário da vistoria foram alterados para 12/11/2026 às 14:00.",
    },
  );
});

test("notifies when placa is rescheduled", () => {
  assert.deepEqual(
    createProcessNotification(
      { placaAgendada: "10/11/2026 às 10:00" },
      { placaAgendada: "15/11/2026 às 15:00" },
    ),
    {
      type: "placa_rescheduled",
      title: "Instalação de placa alterada",
      body: "A data e horário da instalação da placa foram alterados para 15/11/2026 às 15:00.",
    },
  );
});
