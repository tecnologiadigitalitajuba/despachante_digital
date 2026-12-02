# Guia Operacional — AutoDespachante MG

Aplicativo Flutter de serviços de despachante veicular (Minas Gerais).
Cliente envia dados e documentos; a equipe do despachante recebe, analisa,
libera pagamento, agenda/aprova vistoria, encaminha ao DETRAN e disponibiliza
os documentos finais (CRLV-e, CNH, guia IPVA) para download.

> Este guia complementa o `README.md` com o roteiro de deploy, o registro das
> correções aplicadas e o teste ponta a ponta do fluxo cliente → despachante.

---

## 1. Fluxo de uso (ponta a ponta)

### Cliente (aba "Portal do Cliente")
1. Escolhe o serviço no catálogo (1º emplacamento PF/Moto/PJ, transferência,
   licenciamento, etc.).
2. Preenche os campos exigidos e anexa fotos/PDFs dos documentos (câmera,
   galeria ou arquivo PDF).
3. Envia a solicitação — o app cria uma sessão anônima no Firebase, grava o
   processo no Firestore e sobe os anexos no Storage.
4. Após a equipe liberar o pagamento, abre o checkout do Mercado Pago.
5. Com o pagamento confirmado, agenda a vistoria e (no 1º emplacamento) a
   instalação da placa.
6. Acompanha o andamento na linha do tempo e baixa os documentos emitidos.

### Despachante (aba "Painel Despachante")
1. Entra com uma conta de equipe (verificação de acesso no próprio app).
2. Kanban lista todas as solicitações com filtro por situação e busca por
   nome/placa/CPF.
3. Abre a solicitação, visualiza os anexos do cliente e:
   - **Aprovar Docs e Liberar Pagamento** (marca etapas e libera o pagamento);
   - **Aprovar Vistoria** (exige agendamento do cliente);
   - **Enviar/Confirmar DETRAN**;
   - **Confirmar Instalação de Placas**;
   - **Emitir CRLV (Anexar PDFs)** — envia os PDFs ao Storage e disponibiliza
     para o cliente;
   - **Concluir Processo**.
4. Registra reprovação de vistoria com pendências e observações.

---

## 2. Correções aplicadas nesta manutenção

Objetivo: fazer o fluxo funcionar de ponta a ponta (cliente envia → equipe
recebe → equipe avança → cliente recebe os documentos).

| # | Arquivo | Correção |
|---|---------|----------|
| 1 | `firestore.rules` | Liberada a atualização dos campos de agendamento (`vistoriaAgendada`, `placaAgendada`) pelo cliente; allowlist de criação complementada com os documentos emitidos. |
| 2 | `lib/services/active_order_storage.dart` | Sincronização da equipe (`isStaff`) passou a persistir `documentosEmitidos` e `documentosEmitidosPaths`; o cliente passa a gravar **apenas** os agendamentos (status, etapas e pagamento continuam restritos à equipe/backend); `getActiveOrder` agora restaura o processo aberto diretamente do Firestore quando não há cache local (reinstalção/troca de aparelho); pagamento confirmado e documentos emitidos do servidor prevalecem sobre o cache local. |
| 3 | `lib/views/admin_kanban_page.dart` | Os PDFs emitidos (CRLV-e/CNH/IPVA) são enviados para o Cloud Storage em `documentos_emitidos/{protocolo}/...` e referenciados como `storage://...`, ficando acessíveis em qualquer aparelho; botão de conclusão só habilita com o PDF principal selecionado; reprovação de vistoria preservada o agendamento de placa; snackbars de erro guardados contra uso de contexto após async. |
| 4 | `lib/views/tela_acompanhamento_processo.dart` | Corrigida a perda dos agendamentos (`vistoriaAgendada`/`placaAgendada`) ao confirmar pagamento ou agendar vistoria no modelo local. |
| 5 | `storage.rules` | Nova regra para `documentos_emitidos/{requestId}/{fileName}`: leitura pela equipe ou pelo dono do pedido; gravação apenas pela equipe. |

### Validação executada
- `flutter analyze` — **sem issues**.
- `flutter test` — **31/31 testes passando**.
- `flutter build web --release` — build concluído.
- `flutter build apk --debug` — APK gerado em `build/app/outputs/flutter-apk/app-debug.apk`.
- Testes das Functions (`node --test` em `functions/`) — 10/10 passando.

---

## 3. Checklist de configuração no Firebase Console

Projeto: `aplicativo-despachante-online`.

### 3.1 Authentication
- [ ] **Anonymous** habilitado (submissão sem cadastro prévio).
- [ ] **Email/Password** habilitado.
- [ ] **Google** habilitado; no Android, registrar SHA-1 e SHA-256 do certificado
      de release e baixar `google-services.json` atualizado.
- [ ] **Phone** (opcional) — usado no fluxo de vinculação por SMS
      (`claimServiceRequest`).
- [ ] Nenhum provedor de senha deve exigir e-mail verificado para a primeira
      utilização do checkout.

### 3.2 Firestore
- [ ] Banco de dados criado (modo production).
- [ ] Regras atualizadas e publicadas (comando na seção 4); elas bloqueiam
      aprovação da vistoria, avanço ao DETRAN e conclusão fora da sequência.
- [ ] Coleção `usuarios`: conta da equipe com `papel: "despachante"`.
      Exemplo:
      ```
      usuarios/{uid} = { papel: "despachante", nome: "Equipe", atualizadoEm: serverTimestamp() }
      ```
      Administradores: claim customizada `admin: true` (Admin SDK ou Console).

### 3.3 Storage
- [ ] No Console, abrir **Storage** e clicar **Get Started** (bucket padrão).
      Sem esse passo o deploy das regras de Storage retorna
      "Firebase Storage has not been set up".
- [ ] Regras publicadas (seção 4).

### 3.4 Functions (requer plano Blaze)
- [ ] `firebase deploy --only functions --project aplicativo-despachante-online`
      - `claimServiceRequest` (callable — vincula conta por telefone/e-mail);
      - `notificarClienteAtualizacaoProcesso` (envia FCM nas atualizações);
      - `entregarPrimeiroEmplacamentoAoDetran` (cron 13:00, segunda a sexta,
        `America/Sao_Paulo`).
- [ ] FCM configurado para Android (e iOS quando aplicável); cliente deve
      conceder permissão de notificação.

### 3.5 Pagamento Mercado Pago (API externa, fora deste repositório)
- [ ] API de cobrança no ar com verificação do Firebase ID token (Admin SDK).
- [ ] Webhook grava no Firestore, no pedido: `pagamentoConfirmado: true` e
      status `APPROVED`; o app só trata pagamento como quitado nesse status.
- [ ] A confirmação deve ser gravada somente pelo webhook/backend após aprovação
      do Mercado Pago. Depois de `pagamentoConfirmado: true`, o backend não deve
      voltar o campo para `false`, mesmo em caso de estorno ou contestação.
- [ ] URL pública informada via `--dart-define=API_COBRANCAS_BASE_URL=...`.

---

## 4. Comandos de deploy

```powershell
# Na raiz do projeto:
firebase login

# Publicar as regras atualizadas do Firestore
firebase deploy --only firestore:rules --project aplicativo-despachante-online

# Regras do Storage — executar DEPOIS de criar o bucket no Console
firebase deploy --only storage --project aplicativo-despachante-online

# Functions (plano Blaze)
firebase deploy --only functions --project aplicativo-despachante-online
```

Build do aplicativo:

```powershell
flutter pub get
flutter analyze
flutter test

# Debug (desenvolvimento)
flutter build apk --debug

# Release com a API de cobrança pública
flutter build apk --release --dart-define=API_COBRANCAS_BASE_URL=https://sua-api.exemplo.com

# Emulador Android com API local na porta 8000
flutter run --dart-define=API_COBRANCAS_BASE_URL=http://10.0.2.2:8000
```

---

## 5. Roteiro de teste ponta a ponta

1. **Cliente submete**: escolher serviço → preencher dados → anexar PDF/fotos
   → enviar. Confirmar que o processo aparece no kanban da equipe.
2. **Equipe analisa**: aba "Painel Despachante" → abrir solicitação → conferir
   anexos → "1. Aprovar Docs e Liberar Pagamento".
3. **Cliente paga**: checkout MP → status muda para *Pago*; botão
   "Agendar Vistoria Agora" habilita.
4. **Agendamento vistoria**: cliente escolhe data/horário; equipe visualiza o
   agendamento no kanban e aciona "Aprovar Vistoria".
5. **DETRAN**: no 1º emplacamento, equipe confirma aprovação do DETRAN; cliente
   agenda a instalação da placa; equipe confirma a instalação.
6. **Documentos finais**: equipe usa "3. Emitir CRLV (Anexar PDFs)", seleciona
   o PDF principal (e guia IPVA quando 1º emplacamento) → arquivos sobem ao
   Storage; cliente baixa na tela de acompanhamento.
7. **Conclusão**: "4. Marcar Processo como Concluído"; push notification nas
   etapas, quando FCM estiver configurado.

---

## 6. Problemas frequentes

| Sintoma | Causa provável | Ação |
|---|---|---|
| `permission-denied` ao enviar | Anonymous desativado ou regras não publicadas | Habilitar Anonymous no Console e publicar `firestore.rules`. |
| Aba "Painel Despachante" bloqueada | Conta sem `papel: despachante` e sem claim `admin` | Criar `usuarios/{uid}` com `papel: "despachante"`. |
| Erro ao criar checkout | API de cobrança indisponível/URL errada; conta anônima | Subir a API; passar `API_COBRANCAS_BASE_URL`; efetuar cadastro/login antes de pagar. |
| Agendamento de vistoria/placa não aparece para a equipe | Regras antigas ou app sem atualização | Publicar as regras atualizadas e reinstalar o app. |
| CRLV/IPVA não aparece para o cliente | PDF não foi anexado pelo botão de emissão; Storage não inicializado | Anexar PDFs no diálogo "Emitir CRLV"; criar o bucket Storage e publicar `storage.rules`. |
| Deploy Storage: "Firebase Storage has not been set up" | Bucket ainda não criado | Abrir Storage no Console → Get Started → repetir deploy. |
| Processo some após reinstalar o app em outro aparelho | Conta anônima antiga; pedido vinculado ao UID anterior | O app restaura pedidos do usuário logado; usar a vinculação por telefone/e-mail (`claimServiceRequest`) quando disponível. |

---

## 7. Estrutura de dados

- Firestore
  - `solicitacoes_servico/{protocolo}` — processo do cliente (dados, anexos
    metadata, status, etapas, agendamentos, documentos emitidos).
  - `solicitacoes_servico/{protocolo}/cobrancas/{id}` — cobranças do MP.
  - `usuarios/{uid}` — perfis (cliente/despachante).
- Storage
  - `solicitacoes/{protocolo}/{uid}/{arquivo}` — anexos enviados pelo cliente.
  - `documentos_emitidos/{protocolo}/{arquivo}` — PDFs emitidos pela equipe.

## 8. Observações de produção

- A lista de campos/documentos por serviço é um rascunho inicial; conferir os
  requisitos vigentes do DETRAN-MG antes de uso comercial.
- O OCR nativo não roda em builds web/desktop; usar Android/iOS para essa
  funcionalidade.
- Funções agendadas exigem plano **Blaze** no Firebase.
- Não publicar regras de Firestore/Storage permissivas (`allow read, write: if
  true`) — o modelo atual separa cliente (próprio pedido) e equipe (total).
