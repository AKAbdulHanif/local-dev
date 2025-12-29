#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CERT_DIR="${ROOT_DIR}/compose/certs"
mkdir -p "${CERT_DIR}"

CA_KEY="${CERT_DIR}/smtp4dev-ca.key"
CA_CERT="${CERT_DIR}/smtp4dev-ca.pem"
SERVER_KEY="${CERT_DIR}/smtp4dev.key"
SERVER_CERT="${CERT_DIR}/smtp4dev.pem"
SERVER_PFX="${CERT_DIR}/smtp4dev.pfx"
CSR_FILE="${CERT_DIR}/smtp4dev.csr"
EXT_FILE="${CERT_DIR}/smtp4dev-ext.cnf"
CA_SERIAL="${CERT_DIR}/smtp4dev-ca.srl"
EXPIRY_BUFFER_SECONDS=$((30 * 24 * 60 * 60)) # 30 days

cert_valid() {
  local cert_file="$1"
  [ -f "${cert_file}" ] && openssl x509 -checkend "${EXPIRY_BUFFER_SECONDS}" -noout -in "${cert_file}" >/dev/null 2>&1
}

generate_ca() {
  echo "Generating smtp4dev CA certificate..."
  openssl req \
    -x509 \
    -nodes \
    -new \
    -newkey rsa:4096 \
    -sha256 \
    -days 3650 \
    -keyout "${CA_KEY}" \
    -out "${CA_CERT}" \
    -subj "/CN=ccf-local-smtp4dev-ca"
}

ensure_ca() {
  if cert_valid "${CA_CERT}" && [ -f "${CA_KEY}" ]; then
    echo "Reusing existing CA material at ${CA_CERT}"
  else
    rm -f "${CA_KEY}" "${CA_CERT}"
    generate_ca
  fi
}

generate_server_cert() {
  cat > "${EXT_FILE}" <<'EOF'
subjectAltName = DNS:smtp4dev, DNS:localhost
basicConstraints = CA:FALSE
keyUsage = digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
EOF

  echo "Generating smtp4dev server certificate..."
  openssl req \
    -nodes \
    -new \
    -newkey rsa:2048 \
    -sha256 \
    -keyout "${SERVER_KEY}" \
    -out "${CSR_FILE}" \
    -subj "/CN=smtp4dev"

  openssl x509 \
    -req \
    -in "${CSR_FILE}" \
    -CA "${CA_CERT}" \
    -CAkey "${CA_KEY}" \
    -CAcreateserial \
    -out "${SERVER_CERT}" \
    -days 825 \
    -sha256 \
    -extfile "${EXT_FILE}"

  echo "Exporting PKCS#12 bundle for smtp4dev (optional for UI download)..."
  openssl pkcs12 -export -out "${SERVER_PFX}" -inkey "${SERVER_KEY}" -in "${SERVER_CERT}" -certfile "${CA_CERT}" -passout pass:

  rm -f "${CSR_FILE}" "${EXT_FILE}" "${CA_SERIAL}"
  echo "Certificates written to ${CERT_DIR}"
}

server_cert_valid() {
  if ! cert_valid "${SERVER_CERT}" || [ ! -f "${SERVER_KEY}" ]; then
    return 1
  fi
  openssl verify -CAfile "${CA_CERT}" "${SERVER_CERT}" >/dev/null 2>&1
}

ensure_server_cert() {
  if server_cert_valid; then
    echo "Existing smtp4dev server certificate is valid."
  else
    rm -f "${SERVER_CERT}" "${SERVER_KEY}" "${SERVER_PFX}"
    generate_server_cert
  fi
}

ensure_ca
ensure_server_cert
