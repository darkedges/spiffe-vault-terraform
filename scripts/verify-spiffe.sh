#!/usr/bin/env bash
# Proves SPIFFE issuance on a Vault this configuration was applied to. Run it from a shell that has VAULT_ADDR and VAULT_TOKEN set
# (a token that may read the aigateway AppRole credentials). It prints claims, certificate names and PASS/FAIL, never a token or a key.
#
#   bash scripts/verify-spiffe.sh
#
# Settings (environment): TRUST_DOMAIN (darkedges.au), APPROLE_MOUNT (spiffe-approle), ROLE (aigateway),
# SPIFFE_ID (spiffe://$TRUST_DOMAIN/application/production/engineering/aigateway).
set -u
: "${VAULT_ADDR:?set VAULT_ADDR}"; : "${VAULT_TOKEN:?set VAULT_TOKEN}"
TRUST_DOMAIN=${TRUST_DOMAIN:-darkedges.au}; APPROLE_MOUNT=${APPROLE_MOUNT:-spiffe-approle}; ROLE=${ROLE:-aigateway}
SPIFFE_ID=${SPIFFE_ID:-spiffe://$TRUST_DOMAIN/application/production/engineering/$ROLE}
export MSYS_NO_PATHCONV=1 # Git Bash would otherwise turn -subj "/" into a Windows path
for tool in curl jq openssl; do command -v $tool >/dev/null || { echo "missing: $tool"; exit 2; }; done
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT; cd "$work" || exit 2
pass=0; fail=0
ok()  { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1${2:+  ($2)}"; fail=$((fail+1)); }
v()   { curl -s --ssl-no-revoke -m 20 "$@"; }

echo "Vault: $VAULT_ADDR   version: $(v "$VAULT_ADDR/v1/sys/health" | jq -r .version)"

# 1. The issuer and its keys are public.
meta=$(v "$VAULT_ADDR/v1/identity/oidc/.well-known/openid-configuration")
iss=$(echo "$meta" | jq -r .issuer)
[ -n "$iss" ] && [ "$iss" != null ] && ok "OIDC discovery: issuer $iss" || bad "OIDC discovery" "$meta"
keys=$(v "$VAULT_ADDR/v1/identity/oidc/.well-known/keys" | jq '.keys|length')
[ "${keys:-0}" -ge 1 ] && ok "JWKS has $keys key(s), no token needed" || bad "JWKS"

# 2. Sign in as the application identity with AppRole (the credentials are read with your token, then used, never printed).
rid=$(v -H "X-Vault-Token: $VAULT_TOKEN" "$VAULT_ADDR/v1/auth/$APPROLE_MOUNT/role/$ROLE/role-id" | jq -r .data.role_id)
sid=$(v -H "X-Vault-Token: $VAULT_TOKEN" -X POST "$VAULT_ADDR/v1/auth/$APPROLE_MOUNT/role/$ROLE/secret-id" | jq -r .data.secret_id)
tok=$(v -X POST "$VAULT_ADDR/v1/auth/$APPROLE_MOUNT/login" -d "$(jq -n --arg r "$rid" --arg s "$sid" '{role_id:$r,secret_id:$s}')" | jq -r .auth.client_token)
if [ -n "$tok" ] && [ "$tok" != null ]; then ok "AppRole login as $ROLE"; else bad "AppRole login as $ROLE" "is $APPROLE_MOUNT/role/$ROLE there?"; echo "$pass passed, $fail failed"; exit 1; fi
H="X-Vault-Token: $tok"

# 3. The SPIFFE JWT: azp is the SPIFFE ID.
jwt=$(v -H "$H" "$VAULT_ADDR/v1/identity/oidc/token/application_identity" | jq -r .data.token)
claims=$(echo "$jwt" | cut -d. -f2 | tr '_-' '/+' | { read -r p; printf '%s%s' "$p" "$(printf '=%.0s' 1 2 3)" | base64 -d 2>/dev/null; })
echo "      JWT claims: $(echo "$claims" | jq -c '{iss,aud,azp,sub}' 2>/dev/null)"
[ "$(echo "$claims" | jq -r .azp 2>/dev/null)" = "$SPIFFE_ID" ] && ok "JWT azp is $SPIFFE_ID" || bad "JWT azp" "expected $SPIFFE_ID"
[ "$(echo "$claims" | jq -r .iss 2>/dev/null)" = "$iss" ] && ok "JWT iss matches the discovery issuer" || bad "JWT iss differs from the discovery issuer"

# 4. An X.509-SVID for a key made here. The URI SAN is in the CSR: Vault checks it against this identity's own spiffe_id.
sign() { # $1 = subjectAltName
  openssl ecparam -name prime256v1 -genkey -noout -out k.pem 2>/dev/null
  openssl req -new -key k.pem -subj "/" -addext "subjectAltName=$1" -out c.csr 2>/dev/null
  v -H "$H" -X POST "$VAULT_ADDR/v1/pki_intermediate/sign/spiffe-svid" -d "$(jq -n --rawfile csr c.csr '{csr:$csr,ttl:"15m"}')"
}
resp=$(sign "URI:$SPIFFE_ID")
if echo "$resp" | jq -e .data.certificate >/dev/null 2>&1; then
  echo "$resp" | jq -r .data.certificate > svid.pem; echo "$resp" | jq -r '.data.ca_chain[]' > chain.pem
  v "$VAULT_ADDR/v1/pki_root/ca/pem" > root.pem
  san=$(openssl x509 -in svid.pem -noout -ext subjectAltName 2>/dev/null | tail -n +2 | tr -s ' ')
  echo "      SVID SAN:$san"
  [ "$(openssl x509 -in svid.pem -noout -ext subjectAltName 2>/dev/null | grep -c 'URI:')" = 1 ] && ok "SVID has exactly one URI SAN" || bad "SVID URI SAN count"
  echo "$san" | grep -q "URI:$SPIFFE_ID" && ok "SVID names $SPIFFE_ID" || bad "SVID names another ID"
  openssl x509 -in svid.pem -noout -ext basicConstraints 2>/dev/null | grep -q "CA:TRUE" && bad "SVID is a CA" || ok "SVID is not a CA"
  openssl verify -CAfile root.pem -untrusted chain.pem svid.pem >/dev/null 2>&1 && ok "SVID chains to the root (pki_root/ca/pem)" || bad "SVID does not chain to the root"
else bad "SVID signing" "$(echo "$resp" | jq -c .errors)"; fi

# 5. What must be refused.
refused() { echo "$1" | jq -e .errors >/dev/null 2>&1; }
refused "$(sign "URI:spiffe://$TRUST_DOMAIN/application/production/engineering/someone-else")" && ok "another identity's SPIFFE ID is refused" || bad "another identity's SPIFFE ID was signed"
refused "$(sign "URI:https://evil.example/x")"                                                  && ok "a non-SPIFFE URI is refused"            || bad "a non-SPIFFE URI was signed"
refused "$(sign "DNS:evil.example")"                                                            && ok "a DNS name is refused"                  || bad "a DNS name was signed"

echo; echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
