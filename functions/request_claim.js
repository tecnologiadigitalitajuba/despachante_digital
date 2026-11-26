function normalizePhone(phone) {
  let digits = String(phone || "").replace(/\D/g, "");
  if (digits.length === 10 || digits.length === 11) digits = `55${digits}`;
  return digits;
}

function isPhoneMatch(request, verifiedPhone) {
  if (!verifiedPhone) return false;
  return normalizePhone(request.telefoneCliente || request.telefone) ===
    normalizePhone(verifiedPhone);
}

function isEmailMatch(request, email) {
  if (!email) return false;
  const reqEmail = String(
    request.emailCliente || request.email || request.ownerEmail || "",
  )
    .toLowerCase()
    .trim();
  return reqEmail.length > 0 && reqEmail === String(email).toLowerCase().trim();
}

function isAccountMatch(request, verifiedPhone, email) {
  if (isEmailMatch(request, email)) return true;
  if (isPhoneMatch(request, verifiedPhone)) return true;
  return false;
}

module.exports = { isPhoneMatch, normalizePhone, isEmailMatch, isAccountMatch };

