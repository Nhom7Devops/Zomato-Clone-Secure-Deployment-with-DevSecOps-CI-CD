// CI: kiểm tra -> build web & API -> quét bảo mật/DAST -> đẩy image -> ký Cosign -> nhánh gitops.
// Jenkins không có quyền vào cụm Kubernetes; Argo CD kéo thay đổi từ nhánh gitops.
// Pull Request chỉ chạy kiểm tra. Nhánh master kiểm tra và phát hành.

boolean isRelease() {
    // Job Pipeline thường không có BRANCH_NAME, Multibranch có
    return env.CHANGE_ID == null && (env.BRANCH_NAME == null || env.BRANCH_NAME == 'master')
}

pipeline {
    agent any

    triggers {
        githubPush()
        // Build lại sáng thứ Hai để phát hiện CVE mới dù code không đổi
        cron(env.BRANCH_NAME == 'master' ? 'H 2 * * 1' : '')
    }

    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 90, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }

    tools {
        jdk 'jdk17'
        nodejs 'node16' // chỉ để sonar-scanner phân tích JS; lint và test chạy bằng NODE_IMAGE
    }

    environment {
        SCANNER_HOME = tool 'sonar-scanner'
        IMAGE        = 'iamduy06/zomato'     // đổi thì sửa cả k8s/ (base, overlays, policy Kyverno)
        API_IMAGE    = 'iamduy06/zomato-api' // đổi thì sửa cả k8s/ (base, overlays, policy Kyverno)
        NODE_IMAGE   = 'node:24-alpine'      // cùng phiên bản với Dockerfile
    }

    stages {
        stage('Checkout') {
            steps {
                cleanWs()
                checkout scm
                script {
                    env.SOURCE_COMMIT = sh(script: 'git rev-parse HEAD', returnStdout: true).trim()
                    env.IMAGE_TAG = "${env.BUILD_NUMBER}-${env.SOURCE_COMMIT.take(7)}"
                }
            }
        }

        stage('Secret Scan (Gitleaks)') {
            steps {
                sh '''docker run --rm -v "$WORKSPACE:/repo:ro" \
                    -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0='*' \
                    zricethezav/gitleaks:v8.30.1 git /repo --redact --verbose --no-banner'''
            }
        }

        stage('Install Dependencies') {
            steps {
                nodeRun 'npm ci --no-audit --no-fund'
                nodeRun 'cd backend && npm ci --no-audit --no-fund'
            }
        }

        stage('Lint & Test') {
            steps {
                nodeRun 'npm run lint:ci'
                nodeRun 'npm run test:ci'
                nodeRun 'cd backend && npm run lint:ci && npm run test:ci'
            }
        }

        stage('SonarQube Analysis') {
            steps {
                // Bản Community không phân tích theo nhánh nên PR dùng project riêng
                withEnv(["SONAR_ARGS=${isRelease() ? '' : '-Dsonar.projectKey=zomato-pr -Dsonar.projectName=Zomato-PR'}"]) {
                    withSonarQubeEnv('sonar-server') {
                        sh '"$SCANNER_HOME/bin/sonar-scanner" $SONAR_ARGS'
                    }
                }
            }
        }

        stage('Quality Gate') {
            steps {
                timeout(time: 10, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true, credentialsId: 'Sonar-token'
                }
            }
        }

        stage('Trivy FS Scan') {
            steps {
                sh 'trivy fs --scanners vuln --skip-dirs node_modules --include-dev-deps --severity HIGH,CRITICAL --format json -o trivyfs.json package-lock.json'
                sh 'trivy convert --format table -o trivyfs.txt trivyfs.json'
                sh 'trivy fs --scanners vuln --skip-dirs node_modules --include-dev-deps --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 package-lock.json'
                sh 'trivy fs --scanners vuln --skip-dirs node_modules --include-dev-deps --severity HIGH,CRITICAL --format json -o trivyfs-api.json backend/package-lock.json'
                sh 'trivy convert --format table -o trivyfs-api.txt trivyfs-api.json'
                sh 'trivy fs --scanners vuln --skip-dirs node_modules --include-dev-deps --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 backend/package-lock.json'
            }
        }

        stage('Config Scan (Terraform, K8s, Dockerfile)') {
            steps {
                sh 'trivy config --skip-dirs node_modules --skip-dirs backend/node_modules --severity HIGH,CRITICAL --ignorefile .trivyignore.yaml --exit-code 1 .'
                sh 'bash scripts/validate-manifests.sh'
            }
        }

        stage('OWASP Dependency-Check') {
            when { expression { isRelease() } } // chạy lâu, chỉ báo cáo nên bỏ qua ở PR
            steps {
                dependencyCheck additionalArguments: '--scan ./package-lock.json --scan ./backend/package-lock.json --disableYarnAudit --disableNodeAudit --suppression dependency-check-suppressions.xml --format ALL',
                                odcInstallation: 'DP-Check',
                                nvdCredentialsId: 'nvd-api-key'
                dependencyCheckPublisher pattern: '**/dependency-check-report.xml'
            }
        }

        stage('Docker Build') {
            // --no-cache để apk upgrade trong Dockerfile luôn chạy
            steps {
                sh 'docker build --pull --no-cache -t "$IMAGE:$IMAGE_TAG" .'
                sh 'docker build --pull --no-cache -t "$API_IMAGE:$IMAGE_TAG" ./backend'
            }
        }

        stage('Trivy Image Scan') {
            steps {
                sh 'trivy image --scanners vuln --severity HIGH,CRITICAL --format json -o trivyimage.json "$IMAGE:$IMAGE_TAG"'
                sh 'trivy convert --format table -o trivy.txt trivyimage.json'
                sh 'trivy image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 "$IMAGE:$IMAGE_TAG"'
                sh 'trivy image --scanners vuln --severity HIGH,CRITICAL --format json -o trivyimage-api.json "$API_IMAGE:$IMAGE_TAG"'
                sh 'trivy convert --format table -o trivy-api.txt trivyimage-api.json'
                sh 'trivy image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 "$API_IMAGE:$IMAGE_TAG"'
            }
        }

        stage('Generate SBOM') {
            steps {
                sh 'trivy image --format cyclonedx --output sbom-web.cdx.json "$IMAGE:$IMAGE_TAG"'
                sh 'trivy image --format cyclonedx --output sbom-api.cdx.json "$API_IMAGE:$IMAGE_TAG"'
            }
        }

        stage('DAST Scan (OWASP ZAP)') {
            steps {
                script {
                    def dastNet = "zomato-dast-${env.BUILD_NUMBER}"
                    def dastDb  = "zomato-dast-db-${env.BUILD_NUMBER}"
                    def dastApi = "zomato-api"
                    def dastApp = "zomato-dast-app-${env.BUILD_NUMBER}"
                    try {
                        sh """
                            rm -rf "\$WORKSPACE/zap-out"
                            mkdir -p "\$WORKSPACE/zap-out"
                            chmod 777 "\$WORKSPACE/zap-out"
                            docker network create "${dastNet}"
                            DAST_PW="\$(openssl rand -hex 12)"
                            DAST_JWT="\$(openssl rand -hex 24)"
                            docker run -d --name "${dastDb}" --network "${dastNet}" --network-alias zomato-db \
                                -e POSTGRES_DB=zomato -e POSTGRES_USER=zomato -e POSTGRES_PASSWORD="\$DAST_PW" \
                                postgres:17-alpine
                            for i in \$(seq 1 30); do
                                if docker exec "${dastDb}" pg_isready -U zomato -d zomato >/dev/null 2>&1; then break; fi
                                sleep 1
                            done
                            docker run --rm --network "${dastNet}" \
                                -e DATABASE_URL="postgres://zomato:\$DAST_PW@zomato-db:5432/zomato" \
                                "\$API_IMAGE:\$IMAGE_TAG" node src/migrate.js
                            docker run -d --name "${dastApi}-${env.BUILD_NUMBER}" --network "${dastNet}" --network-alias zomato-api \
                                --read-only --tmpfs /tmp:size=32m --cap-drop ALL --security-opt no-new-privileges \
                                -e NODE_ENV=production -e PORT=4000 \
                                -e DATABASE_URL="postgres://zomato:\$DAST_PW@zomato-db:5432/zomato" \
                                -e JWT_SECRET="\$DAST_JWT" \
                                "\$API_IMAGE:\$IMAGE_TAG"
                            for i in \$(seq 1 20); do
                                if docker exec "${dastApi}-${env.BUILD_NUMBER}" wget -q --spider http://127.0.0.1:4000/healthz; then break; fi
                                sleep 1
                            done
                            docker run -d --name "${dastApp}" --network "${dastNet}" \
                                --read-only --tmpfs /tmp:size=32m --tmpfs /var/cache/nginx:size=32m \
                                --cap-drop ALL --security-opt no-new-privileges \
                                "\$IMAGE:\$IMAGE_TAG"
                            for i in \$(seq 1 20); do
                                if docker exec "${dastApp}" wget -q --spider http://127.0.0.1:3000/healthz; then break; fi
                                sleep 1
                            done
                            # Chạy bằng user mặc định (zap, UID 1000) để ghi được /home/zap/zap.yaml
                            docker run --rm --network "${dastNet}" \
                                -v "\$WORKSPACE/zap-out:/zap/wrk:rw" \
                                ghcr.io/zaproxy/zaproxy:stable zap-baseline.py \
                                -t "http://${dastApp}:3000" \
                                -r zap-report.html -J zap-report.json -I
                            docker run --rm --network "${dastNet}" \
                                -v "\$WORKSPACE/zap-out:/zap/wrk:rw" \
                                ghcr.io/zaproxy/zaproxy:stable zap-baseline.py \
                                -t "http://${dastApp}:3000/api/restaurants" \
                                -r zap-api-report.html -J zap-api-report.json -I
                            cp "\$WORKSPACE/zap-out"/zap-*.html "\$WORKSPACE/zap-out"/zap-*.json "\$WORKSPACE/"
                        """
                    } finally {
                        sh """
                            docker rm -f '${dastApp}' '${dastApi}-${env.BUILD_NUMBER}' '${dastDb}' >/dev/null 2>&1 || true
                            docker network rm '${dastNet}' >/dev/null 2>&1 || true
                            rm -rf "\$WORKSPACE/zap-out" 2>/dev/null || docker run --rm -v "\$WORKSPACE:/w" alpine rm -rf /w/zap-out || true
                        """
                    }
                }
            }
        }

        stage('Push Image') {
            when { expression { isRelease() } }
            steps {
                script {
                    withDockerRegistry(credentialsId: 'docker', toolName: 'docker') {
                        sh 'docker push "$IMAGE:$IMAGE_TAG"'
                        sh 'docker push "$API_IMAGE:$IMAGE_TAG"'
                    }
                    env.IMAGE_DIGEST = sh(
                        script: '''docker inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$IMAGE:$IMAGE_TAG" | grep "^$IMAGE@" | head -n1 | cut -d@ -f2''',
                        returnStdout: true).trim()
                    env.API_IMAGE_DIGEST = sh(
                        script: '''docker inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$API_IMAGE:$IMAGE_TAG" | grep "^$API_IMAGE@" | head -n1 | cut -d@ -f2''',
                        returnStdout: true).trim()
                }
            }
        }

        stage('Sign Image (Cosign)') {
            when { expression { isRelease() } }
            steps {
                script {
                    try {
                        withDockerRegistry(credentialsId: 'docker', toolName: 'docker') {
                            withCredentials([
                                file(credentialsId: 'cosign-key', variable: 'COSIGN_KEY_FILE'),
                                string(credentialsId: 'cosign-password', variable: 'COSIGN_PASSWORD')
                            ]) {
                                sh '''
                                    set -eu
                                    if command -v cosign >/dev/null 2>&1; then
                                        cosign sign --yes --key "$COSIGN_KEY_FILE" "$IMAGE@$IMAGE_DIGEST" "$API_IMAGE@$API_IMAGE_DIGEST"
                                        cosign public-key --key "$COSIGN_KEY_FILE" > cosign-check.pub
                                        cosign verify --key cosign-check.pub "$IMAGE@$IMAGE_DIGEST" "$API_IMAGE@$API_IMAGE_DIGEST"
                                        rm -f cosign-check.pub
                                    else
                                        DOCKER_CFG="${DOCKER_CONFIG:-$HOME/.docker}"
                                        docker run --rm -e COSIGN_PASSWORD="$COSIGN_PASSWORD" \
                                            -v "$COSIGN_KEY_FILE:/cosign.key:ro" \
                                            -v "$DOCKER_CFG:/root/.docker:ro" \
                                            ghcr.io/sigstore/cosign/cosign:v2.4.3 \
                                            sign --yes --key /cosign.key "$IMAGE@$IMAGE_DIGEST" "$API_IMAGE@$API_IMAGE_DIGEST"
                                        docker run --rm -e COSIGN_PASSWORD="$COSIGN_PASSWORD" \
                                            -v "$COSIGN_KEY_FILE:/cosign.key:ro" \
                                            ghcr.io/sigstore/cosign/cosign:v2.4.3 \
                                            public-key --key /cosign.key > cosign-check.pub
                                        docker run --rm \
                                            -v "$PWD/cosign-check.pub:/cosign.pub:ro" \
                                            -v "$DOCKER_CFG:/root/.docker:ro" \
                                            ghcr.io/sigstore/cosign/cosign:v2.4.3 \
                                            verify --key /cosign.pub "$IMAGE@$IMAGE_DIGEST" "$API_IMAGE@$API_IMAGE_DIGEST"
                                        rm -f cosign-check.pub
                                    fi
                                '''
                            }
                        }
                    } catch (Exception e) {
                        if (e.message?.contains('cosign-key') || e.message?.contains('cosign-password')) {
                            echo '[WARN] Chua cau hinh Jenkins Credentials cosign-key/cosign-password, bo qua buoc ky Cosign.'
                        } else {
                            throw e
                        }
                    }
                }
            }
        }

        stage('Update GitOps') {
            when { expression { isRelease() } }
            steps {
                withCredentials([gitUsernamePassword(credentialsId: 'github-token', gitToolName: 'Default')]) {
                    sh 'bash scripts/release-gitops.sh'
                }
            }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: 'trivy*.txt, trivy*.json, sbom*.json, zap-*.html, zap-*.json, dependency-check-report.*', allowEmptyArchive: true
            sh 'docker rmi "$IMAGE:$IMAGE_TAG" "$API_IMAGE:$IMAGE_TAG" || true; docker image prune -f || true'
        }
        success {
            script {
                notifyDiscord(isRelease()
                    ? "THANH CONG: ${env.JOB_NAME} #${env.BUILD_NUMBER} - tag ${env.IMAGE_TAG} (web + api). Dev tu dong bo, prod cho SYNC tren Argo CD. ${env.BUILD_URL}"
                    : "KIEM TRA DAT: ${env.JOB_NAME} #${env.BUILD_NUMBER} - ${env.BUILD_URL}")
            }
        }
        failure {
            script { notifyDiscord("THAT BAI: ${env.JOB_NAME} #${env.BUILD_NUMBER} - ${env.BUILD_URL}console") }
        }
    }
}

// Chạy npm bằng UID của Jenkins để cleanWs() xóa được file
void nodeRun(String command) {
    withEnv(["NODE_COMMAND=${command}"]) {
        sh '''docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e CI=true \
            -v "$WORKSPACE:/app" -w /app "$NODE_IMAGE" sh -c "$NODE_COMMAND"'''
    }
}

void notifyDiscord(String text) {
    withCredentials([string(credentialsId: 'discord-webhook', variable: 'WEBHOOK')]) {
        withEnv(["MESSAGE=${text}"]) {
            sh 'curl -s --form-string "content=$MESSAGE" "$WEBHOOK" || true'
        }
    }
}
