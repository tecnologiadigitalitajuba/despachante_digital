const assert = require("node:assert/strict");
const test = require("node:test");
const {
  isPhoneMatch,
  normalizePhone,
  isEmailMatch,
  isAccountMatch,
} = require("./request_claim");

test("normalizes Brazilian phone numbers consistently", () => {
  assert.equal(normalizePhone("(31) 99999-1234"), "5531999991234");
  assert.equal(normalizePhone("+55 31 99999-1234"), "5531999991234");
});

test("matches only the phone number recorded with the request", () => {
  assert.equal(
    isPhoneMatch(
      { telefoneCliente: "(31) 99999-1234" },
      "+55 31 99999-1234",
    ),
    true,
  );
  assert.equal(
    isPhoneMatch({ telefoneCliente: "(31) 99999-1234" }, "+55 31 98888-1234"),
    false,
  );
});

test("matches email address recorded with the request", () => {
  assert.equal(
    isEmailMatch({ emailCliente: "cliente@exemplo.com" }, "cliente@exemplo.com"),
    true,
  );
  assert.equal(
    isEmailMatch({ emailCliente: "cliente@exemplo.com" }, "outro@exemplo.com"),
    false,
  );
});

test("matches account by email or phone", () => {
  assert.equal(
    isAccountMatch(
      { emailCliente: "cliente@exemplo.com" },
      null,
      "cliente@exemplo.com",
    ),
    true,
  );
  assert.equal(
    isAccountMatch(
      { telefoneCliente: "(31) 99999-1234" },
      "+55 31 99999-1234",
      "diferente@exemplo.com",
    ),
    true,
  );
});

