#!/bin/bash
# Redirect output for debugging/logs
exec > >(tee /var/log/user-data.log|logger -t user-data -s2) 2>&1

echo "==> Updating System Packages..."
dnf update -y

echo "==> Installing EPEL (Extra Packages for Enterprise Linux) & Ansible..."
dnf install -y https://dl.fedoraproject.org/pub/epel/epel-release-latest-9.noarch.rpm
dnf install -y ansible git curl unzip

echo "==> Installing Container Tooling & Docker Engine Compatibility..."
# ECS Agent relies heavily on a standard Docker daemon API.
dnf config-manager --add-repo https://download.docker.com/linux/rhel/docker-ce.repo
dnf install -y docker-ce docker-ce-cli containerd.io
systemctl enable --now docker

echo "==> Configuring and Installing AWS ECS Agent..."
mkdir -p /etc/ecs /var/log/ecs /var/lib/ecs/data
cat << EOF > /etc/ecs/ecs.config
ECS_CLUSTER=${cluster_name}
ECS_LOGFILE=/log/ecs-agent.log
ECS_LOGLEVEL=info
ECS_DATADIR=/data
EOF

# Download and run the Amazon ECS Container Agent natively via Docker
docker run --name ecs-agent \
  --detach=true \
  --restart=always \
  --volume=/var/run:/var/run \
  --volume=/log:/log \
  --volume=/var/lib/ecs/data:/data \
  --volume=/etc/ecs:/etc/ecs \
  --net=host \
  --env-file=/etc/ecs/ecs.config \
  amazon/amazon-ecs-agent:latest

echo "==> Installing Infrastructure Monitoring Tools (Prometheus Node Exporter)..."
# Setting up node_exporter as a lightweight background metric collector
cd /tmp
curl -LO https://github.com/prometheus/node_exporter/releases/download/v1.7.0/node_exporter-1.7.0.linux-amd64.tar.gz
tar -xvf node_exporter-1.7.0.linux-amd64.tar.gz
mv node_exporter-1.7.0.linux-amd64/node_exporter /usr/local/bin/

cat << EOF > /etc/systemd/system/node_exporter.service
[Unit]
Description=Node Exporter
After=network.target

[Service]
User=nobody
ExecStart=/usr/local/bin/node_exporter

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now node_exporter

echo "==> Installing CloudWatch Unified Agent..."
rpm -Uvh https://s3.amazonaws.com/amazoncloudwatch-agent/redhat/amd64/latest/amazon-cloudwatch-agent.rpm
# System configurations will automatically stream metrics to AWS CloudWatch 
systemctl enable --now amazon-cloudwatch-agent

echo "==> Bootstrapping Sequence Complete."
