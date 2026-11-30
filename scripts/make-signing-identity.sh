#!/usr/bin/env bash
# Beacon'ı her derlemede AYNI imzayla imzalamak için yerel, kendinden imzalı bir
# kod imzalama sertifikası oluşturur ve oturum anahtar zincirine ekler.
#
# Neden: geçici (ad-hoc) imza her derlemede değişir. macOS, Anahtar Zinciri'ndeki
# API anahtarına verilen "Her Zaman İzin Ver" iznini imzaya bağladığı için her
# yeni derlemede parolayı yeniden sorar. Sabit bir sertifikayla izin kalıcı olur.
#
# Sertifika yalnızca bu Mac'te geçerlidir ve yalnızca kod imzalamak içindir
# (başka bir şeye güvenilmez). Silmek için: Anahtar Zinciri Erişimi › "Beacon Local Signing".
set -euo pipefail

NAME="Beacon Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
    echo "✓ \"$NAME\" zaten var."
    exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
chmod 700 "$WORK"
PASS="$(openssl rand -hex 16)"

cat > "$WORK/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CNF

echo "→ Sertifika oluşturuluyor…"
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -config "$WORK/cert.cnf" 2>/dev/null
openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -name "$NAME" -out "$WORK/identity.p12" -passout "pass:$PASS" 2>/dev/null

echo "→ Anahtar zincirine ekleniyor…"
# Özel anahtarı yalnızca codesign kullanabilir.
security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null
echo "✓ \"$NAME\" oluşturuldu."
