#!/bin/bash
set -e

echo "🔧 Ažuriranje sustava..."
apt update
DEBIAN_FRONTEND=noninteractive apt install -y nginx vsftpd msmtp msmtp-mta mailutils hostapd dnsmasq ufw fail2ban openssl

# Nginx + HTTPS
mkdir -p /etc/nginx/ssl /var/www/admin
openssl req -x509 -nodes -days 3650 -newkey rsa:2048 -keyout /etc/nginx/ssl/admin.local.key -out /etc/nginx/ssl/admin.local.crt -subj "/CN=admin.local"
echo "<h1>CM4 Server Ready</h1>" > /var/www/admin/index.html
cat > /etc/nginx/sites-available/default <<'EOF'
server { listen 80; return 301 https://\$host\$request_uri; }
server {
    listen 443 ssl http2;
    ssl_certificate /etc/nginx/ssl/admin.local.crt;
    ssl_certificate_key /etc/nginx/ssl/admin.local.key;
    root /var/www/admin;
    index index.html;
    location / { try_files \$uri \$uri/ =404; }
}
EOF
nginx -t && systemctl reload nginx

# vsftpd
cat > /etc/vsftpd.conf <<'EOF'
listen=YES
anonymous_enable=NO
local_enable=YES
write_enable=YES
local_umask=022
chroot_local_user=YES
allow_writeable_chroot=YES
pasv_enable=YES
pasv_min_port=40000
pasv_max_port=50000
pasv_address=192.168.42.1
local_root=/home/\$USER/ftp
EOF
useradd -m -s /bin/bash uploader 2>/dev/null || true
echo "uploader:upload123" | chpasswd
mkdir -p /home/uploader/ftp/files
chown nobody:nogroup /home/uploader/ftp && chmod a-w /home/uploader/ftp
chown uploader:uploader /home/uploader/ftp/files
systemctl enable vsftpd --now

# msmtp
read -sp "📧 Unesite SMTP lozinku za smtp.cloud2.video: " PASS
cat > /etc/msmtprc <<EOF
defaults
auth on
tls on
tls_trust_file /etc/ssl/certs/ca-certificates.crt
logfile /var/log/msmtp.log
account cloud2
host smtp.cloud2.video
port 587
from admin@cloud2.video
user admin@cloud2.video
password \$PASS
account default : cloud2
EOF
chmod 600 /etc/msmtprc
usermod -a -G mail ubuntu

# Wi-Fi AP
systemctl disable wpa_supplicant
cat > /etc/hostapd/hostapd.conf <<'EOF'
interface=wlan0
driver=nl80211
ssid=CM4-Local
hw_mode=g
channel=7
wmm_enabled=0
macaddr_acl=0
auth_algs=1
ignore_broadcast_ssid=0
wpa=2
wpa_passphrase=SecurePass123!
wpa_key_mgmt=WPA-PSK
rsn_pairwise=CCMP
EOF
chmod 600 /etc/hostapd/hostapd.conf
sed -i 's/#DAEMON_CONF=""/DAEMON_CONF="\/etc\/hostapd\/hostapd.conf"/' /etc/default/hostapd
cat > /etc/dnsmasq.conf <<'EOF'
interface=wlan0
dhcp-range=192.168.42.10,192.168.42.50,255.255.255.0,24h
EOF
cat > /etc/network/interfaces.d/wlan0 <<'EOF'
auto wlan0
iface wlan0 inet static
    address 192.168.42.1
    netmask 255.255.255.0
EOF
systemctl unmask hostapd
systemctl enable hostapd dnsmasq
systemctl restart hostapd dnsmasq

# Sigurnost
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow 21/tcp
ufw allow 40000:50000/tcp
ufw allow from 192.168.42.0/24
ufw --force enable
systemctl enable fail2ban --now

echo
echo "✅ Sve je postavljeno!"
echo "📶 Povežite se na Wi-Fi: CM4-Local (lozinka: SecurePass123!)"
echo "🌐 Otvorite: https://192.168.42.1"
