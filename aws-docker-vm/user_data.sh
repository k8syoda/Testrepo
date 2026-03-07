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

echo "=== Bootstrap complete ==="
echo "Docker version: $(docker --version)"
echo "Docker Compose version: $(docker compose version)"
