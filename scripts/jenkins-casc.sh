#!/bin/bash
# Cài plugin từ jenkins/plugins.txt và nạp jenkins/casc.yaml cho Jenkins.
# Credentials vẫn nhập riêng vào Jenkins Credentials.
# Dùng: sudo bash scripts/jenkins-casc.sh
set -euo pipefail
[ "$(id -u)" -eq 0 ] || exec sudo -E bash "$0" "$@"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_MANAGER_VERSION="${PLUGIN_MANAGER_VERSION:-2.13.2}"
PLUGIN_MANAGER_JAR="/usr/local/lib/jenkins-plugin-manager.jar"

if [ ! -f "$PLUGIN_MANAGER_JAR" ]; then
  echo ">>> Tải jenkins-plugin-manager v${PLUGIN_MANAGER_VERSION}"
  curl -fsSL -o "$PLUGIN_MANAGER_JAR" \
    "https://github.com/jenkinsci/plugin-installation-manager-tool/releases/download/${PLUGIN_MANAGER_VERSION}/jenkins-plugin-manager-${PLUGIN_MANAGER_VERSION}.jar"
fi

echo ">>> Cài plugin từ jenkins/plugins.txt"
java -jar "$PLUGIN_MANAGER_JAR" \
  --war /usr/share/java/jenkins.war \
  --plugin-file "$ROOT/jenkins/plugins.txt" \
  --plugin-download-directory /var/lib/jenkins/plugins

chown -R jenkins:jenkins /var/lib/jenkins/plugins

echo ">>> Cấu hình CASC_JENKINS_CONFIG cho service jenkins"
mkdir -p /etc/systemd/system/jenkins.service.d
cat > /etc/systemd/system/jenkins.service.d/casc.conf <<EOF
[Service]
Environment="CASC_JENKINS_CONFIG=${ROOT}/jenkins/casc.yaml"
Environment="JAVA_OPTS=-Djenkins.install.runSetupWizard=false"
EOF

systemctl daemon-reload
systemctl restart jenkins
echo ">>> Xong. Đang chờ Jenkins áp dụng cấu hình từ jenkins/casc.yaml."
