#!/bin/bash
set -euo pipefail
exec > >(tee /var/log/user_data.log) 2>&1

echo "=== Starting EC2 user_data bootstrap ==="

# ─── System Update ────────────────────────────────────────────────────────────
dnf update -y

# ─── Install Docker ───────────────────────────────────────────────────────────
dnf install -y docker
systemctl enable docker
systemctl start docker

# ─── Install Docker Compose (v2 plugin) ───────────────────────────────────────
DOCKER_COMPOSE_VERSION="v2.27.0"
mkdir -p /usr/local/lib/docker/cli-plugins
curl -SL "https://github.com/docker/compose/releases/download/$${DOCKER_COMPOSE_VERSION}/docker-compose-linux-x86_64" \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

# ─── Create OS Users ──────────────────────────────────────────────────────────
%{ for user in users ~}
echo "--- Creating user: ${user} ---"
useradd -m -s /bin/bash "${user}"

# Add user to docker group so they can run containers without sudo
usermod -aG docker "${user}"

# Set up .ssh directory for key-based auth
mkdir -p /home/${user}/.ssh
chmod 700 /home/${user}/.ssh
touch /home/${user}/.ssh/authorized_keys
chmod 600 /home/${user}/.ssh/authorized_keys
chown -R "${user}:${user}" /home/${user}/.ssh

echo "    [NOTE] Add public SSH key for ${user} to /home/${user}/.ssh/authorized_keys"
%{ endfor ~}

# ─── Harden SSH ───────────────────────────────────────────────────────────────
# Disable password authentication — key-based only
sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
systemctl restart sshd

# ─── Configure firewalld (OS-level, defence in depth) ─────────────────────────
if systemctl is-active --quiet firewalld; then
  firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="70.106.201.114/32" port port="22" protocol="tcp" accept'
  firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="70.106.201.114/32" port port="443" protocol="tcp" accept'
  firewall-cmd --permanent --set-default-zone=drop
  firewall-cmd --reload
fi

echo "=== Bootstrap complete (base) ==="
echo "Docker version: $(docker --version)"
echo "Docker Compose version: $(docker compose version)"

# ─── Web Container: Generate Test TLS Certificate ─────────────────────────────
APP_DIR=/opt/docker-web
mkdir -p "$APP_DIR/certs"

# Fetch public IP via IMDSv2 for use as the certificate Subject/SAN
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" \
  "http://169.254.169.254/latest/meta-data/public-ipv4" 2>/dev/null || echo "localhost")
echo "Public IP for cert: $PUBLIC_IP"

# Generate a self-signed RSA-2048 certificate (10-year test cert)
openssl req -x509 -nodes -days 3650 \
  -newkey rsa:2048 \
  -keyout "$APP_DIR/certs/server.key" \
  -out    "$APP_DIR/certs/server.crt" \
  -subj   "/C=US/ST=Test/L=Test/O=DockerVM/CN=$PUBLIC_IP" \
  -addext "subjectAltName=IP:$PUBLIC_IP,DNS:localhost"

chmod 600 "$APP_DIR/certs/server.key"
chmod 644 "$APP_DIR/certs/server.crt"
echo "Self-signed TLS cert generated for IP: $PUBLIC_IP"

# ─── Web Container: Write Source Files ────────────────────────────────────────

cat > "$APP_DIR/Dockerfile" << 'DOCKERFILE_EOF'
FROM nginx:alpine

RUN rm /etc/nginx/conf.d/default.conf

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY index.html /usr/share/nginx/html/index.html

EXPOSE 443
DOCKERFILE_EOF

cat > "$APP_DIR/nginx.conf" << 'NGINX_EOF'
server {
    listen 443 ssl;
    server_name _;

    ssl_certificate     /etc/nginx/certs/server.crt;
    ssl_certificate_key /etc/nginx/certs/server.key;

    ssl_protocols             TLSv1.2 TLSv1.3;
    ssl_ciphers               ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384;
    ssl_prefer_server_ciphers off;
    ssl_session_timeout       1d;
    ssl_session_cache         shared:SSL:10m;

    add_header Strict-Transport-Security "max-age=63072000" always;
    add_header X-Frame-Options           DENY                always;
    add_header X-Content-Type-Options    nosniff             always;

    location / {
        root  /usr/share/nginx/html;
        index index.html;
    }
}
NGINX_EOF

cat > "$APP_DIR/index.html" << 'HTML_EOF'
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Docker Web Container</title>
  <style>
    body { font-family: system-ui, sans-serif; display: flex; align-items: center;
           justify-content: center; min-height: 100vh; margin: 0;
           background: #0f172a; color: #e2e8f0; }
    .card { text-align: center; padding: 2.5rem 3rem; border: 1px solid #334155;
            border-radius: 12px; background: #1e293b; }
    h1 { color: #38bdf8; margin-bottom: 0.5rem; }
    .badge { display: inline-block; margin-top: 1rem; padding: 0.3rem 0.8rem;
             background: #166534; color: #bbf7d0; border-radius: 999px;
             font-size: 0.85rem; font-weight: 600; }
    p { color: #94a3b8; }
  </style>
</head>
<body>
  <div class="card">
    <h1>Docker Web Container</h1>
    <p>HTTPS is working with a self-signed test certificate.</p>
    <p>Running on AWS EC2 &bull; Port 443</p>
    <span class="badge">&#10003; Container healthy</span>
  </div>
</body>
</html>
HTML_EOF

cat > "$APP_DIR/docker-compose.yml" << 'COMPOSE_EOF'
services:
  web:
    build: .
    image: docker-web:latest
    container_name: web
    ports:
      - "443:443"
    volumes:
      - /opt/docker-web/certs:/etc/nginx/certs:ro
    restart: unless-stopped
    healthcheck:
      test: ["CMD", "wget", "-qO-", "--no-check-certificate", "https://localhost/"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 10s
COMPOSE_EOF

# ─── Web Container: Build & Start ─────────────────────────────────────────────
cd "$APP_DIR"
docker compose build --no-cache
docker compose up -d

echo "=== Web container started on port 443 ==="
echo "Test with: curl -k https://$PUBLIC_IP/"
