#!/bin/bash
set -e

echo "======================================"
echo " n8n + NGINX + SSL (Oracle Linux)"
echo "======================================"

# ===== INPUT =====
read -p "🌐 Domain: " DOMAIN
read -p "📧 Email: " EMAIL
read -p "🔌 Port (default 5678): " N8N_PORT
read -p "👤 User (default n8n): " N8N_USER

N8N_PORT=${N8N_PORT:-5678}
N8N_USER=${N8N_USER:-n8n}

echo ""
echo "Domain: $DOMAIN"
echo "Email: $EMAIL"
echo ""

read -p "Continue? (y/n): " CONFIRM
[[ "$CONFIRM" != "y" ]] && exit 1

# ===== INSTALL =====

echo "🔄 Updating system..."
sudo dnf update -y

echo "📦 Installing dependencies..."
sudo dnf install -y curl nginx gcc-c++ make

echo "🟢 Installing Node.js (LTS)..."
curl -fsSL https://rpm.nodesource.com/setup_lts.x | sudo bash -
sudo dnf install -y nodejs

echo "👤 Creating user..."
sudo useradd -m -s /bin/bash $N8N_USER || true

echo "📦 Installing n8n..."
sudo npm install -g n8n

echo "⚙️ Creating systemd service..."
sudo tee /etc/systemd/system/n8n.service > /dev/null <<EOF
[Unit]
Description=n8n Workflow Automation
After=network.target

[Service]
Type=simple
User=$N8N_USER
Restart=always
RestartSec=10

Environment=NODE_ENV=production
Environment=N8N_PORT=$N8N_PORT
Environment=N8N_HOST=$DOMAIN
Environment=N8N_PROTOCOL=https
Environment=WEBHOOK_URL=https://$DOMAIN/

ExecStart=/usr/bin/n8n

[Install]
WantedBy=multi-user.target
EOF

echo "🔁 Starting n8n..."
sudo systemctl daemon-reexec
sudo systemctl daemon-reload
sudo systemctl enable n8n
sudo systemctl start n8n

echo "🌐 Configuring NGINX..."
sudo tee /etc/nginx/conf.d/n8n.conf > /dev/null <<EOF
server {
    listen 80;
    server_name $DOMAIN;

    location / {
        proxy_pass http://localhost:$N8N_PORT;

        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;

        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
EOF

sudo nginx -t
sudo systemctl enable nginx
sudo systemctl restart nginx

echo "🔐 Installing Certbot..."
sudo dnf install -y epel-release
sudo dnf install -y certbot python3-certbot-nginx

echo "🔒 Getting SSL..."
sudo certbot --nginx -d $DOMAIN --agree-tos -m $EMAIL --non-interactive --redirect

echo "🔁 Enable auto-renew..."
sudo systemctl enable certbot-renew.timer || true

echo "✅ DONE!"
echo "🌍 https://$DOMAIN"