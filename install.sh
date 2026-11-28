#!/usr/bin/env bash
set -euo pipefail

clear
echo "=========================================="
echo "   S-onion - Installer"
echo "=========================================="
echo

if [ "$EUID" -ne 0 ]; then
  echo "[!] Root gerekli. 'sudo bash $0' ile tekrar çalıştır."
  exit 1
fi

if command -v systemctl >/dev/null 2>&1 && systemctl list-units >/dev/null 2>&1; then
  INIT="systemd"
else
  INIT="service"
fi

echo "[+] Init sistemi: $INIT"
echo "[+] Paketler kuruluyor..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y tor nginx ufw curl

echo "[+] Tor yapılandırılıyor..."
mkdir -p /var/lib/tor/hidden_service /var/log/tor
chmod 700 /var/lib/tor/hidden_service
chown -R debian-tor:debian-tor /var/lib/tor /var/log/tor

cat > /etc/tor/torrc <<'EOF'
HiddenServiceDir /var/lib/tor/hidden_service/
HiddenServicePort 80 127.0.0.1:80
Log notice file /var/log/tor/notices.log
EOF

echo "[+] Nginx yapılandırılıyor..."
rm -f /etc/nginx/sites-enabled/default

cat > /etc/nginx/sites-available/s-onion <<'EOF'
server {
    listen 127.0.0.1:80 default_server;
    server_name _;

    location / {
        root /var/www/s-onion;
        index index.html;
    }
}
EOF

ln -sf /etc/nginx/sites-available/s-onion /etc/nginx/sites-enabled/s-onion

mkdir -p /var/www/s-onion
cat > /var/www/s-onion/index.html <<'EOF'
<!DOCTYPE html>
<html lang="tr">
<head>
<meta charset="UTF-8">
<title>S-onion Active</title>
<style>
body { background:#000; color:#0f0; font-family:monospace; text-align:center; padding-top:20%; }
</style>
</head>
<body>
<h1>S-onion is ONLINE</h1>
<p>Tor Hidden Service Active</p>
</body>
</html>
EOF

nginx -t

echo "[+] Firewall kontrol ediliyor..."
if ufw status >/dev/null 2>&1; then
  ufw --force reset >/dev/null
  ufw default deny incoming >/dev/null
  ufw default allow outgoing >/dev/null
  ufw --force enable >/dev/null || echo "[!] UFW bu ortamda aktif edilemedi (WSL'de normal olabilir)."
fi

echo "[+] Servisler başlatılıyor..."
if [ "$INIT" = "systemd" ]; then
  systemctl restart nginx
  systemctl restart tor
else
  service nginx restart
  service tor restart
fi

HOSTNAME_FILE="/var/lib/tor/hidden_service/hostname"
for _ in $(seq 1 15); do
  if [ -s "$HOSTNAME_FILE" ]; then
    break
  fi
  sleep 1
done

echo
echo "=========================================="
if [ -s "$HOSTNAME_FILE" ]; then
  echo "[✓] ONION ADRESİN:"
  cat "$HOSTNAME_FILE"
else
  echo "[!] Onion adresi henüz üretilmedi. Kontrol et:"
  echo "    tail -n 30 /var/log/tor/notices.log"
fi
echo "=========================================="
