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
