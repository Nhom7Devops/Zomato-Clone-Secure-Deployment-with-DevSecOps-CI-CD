// CI: kiểm tra -> build -> quét -> đẩy image -> ghi tag vào nhánh "gitops".
// Jenkins KHÔNG có quyền vào cụm Kubernetes. Việc triển khai do Argo CD thực hiện.
//
// Pull Request: chỉ chạy các cổng kiểm tra, không phát hành.
// Nhánh master: kiểm tra và phát hành.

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
        IMAGE        = 'iamduy06/zomato' // đổi thì sửa cả k8s/ (base, overlays, policy Kyverno)
        NODE_IMAGE   = 'node:24-alpine' // cùng phiên bản với Dockerfile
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
            steps { nodeRun 'npm ci --no-audit --no-fund' }
        }

        stage('Lint & Test') {
            steps {
                nodeRun 'npm run lint:ci'
                nodeRun 'npm run test:ci'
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
                // Báo cáo đầy đủ, gồm cả công cụ build (devDependencies): chỉ để theo dõi
                sh 'trivy fs --scanners vuln --skip-dirs node_modules --include-dev-deps --severity HIGH,CRITICAL --format json -o trivyfs.json .'
                sh 'trivy convert --format table -o trivyfs.txt trivyfs.json'
                // Cổng chặn: thư viện chạy thật, đã có bản vá
                sh 'trivy fs --scanners vuln --skip-dirs node_modules --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 .'
            }
        }

        stage('Config Scan (Terraform, K8s, Dockerfile)') {
            steps {
                sh 'trivy config --skip-dirs node_modules --severity HIGH,CRITICAL --ignorefile .trivyignore.yaml --exit-code 1 .'
                sh 'bash scripts/validate-manifests.sh'
            }
        }

        stage('OWASP Dependency-Check') {
            when { expression { isRelease() } } // chạy lâu, chỉ báo cáo nên bỏ qua ở PR
            steps {
                dependencyCheck additionalArguments: '--scan ./package-lock.json --disableYarnAudit --disableNodeAudit --suppression dependency-check-suppressions.xml --format ALL',
                                odcInstallation: 'DP-Check',
                                nvdCredentialsId: 'nvd-api-key'
                dependencyCheckPublisher pattern: '**/dependency-check-report.xml'
            }
        }

        stage('Docker Build') {
            // --no-cache để apk upgrade trong Dockerfile luôn chạy
            // và image giữ nguyên các gói cũ đã có lỗ hổng
            steps { sh 'docker build --pull --no-cache -t "$IMAGE:$IMAGE_TAG" .' }
        }

        stage('Trivy Image Scan') {
            steps {
                sh 'trivy image --scanners vuln --severity HIGH,CRITICAL --format json -o trivyimage.json "$IMAGE:$IMAGE_TAG"'
                sh 'trivy convert --format table -o trivy.txt trivyimage.json'
                // Cổng chặn: chạy TRƯỚC khi push nên image lỗi không lên Docker Hub
                sh 'trivy image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 "$IMAGE:$IMAGE_TAG"'
            }
        }

        stage('Generate SBOM') {
            steps {
                sh 'trivy image --format cyclonedx --output sbom.cdx.json "$IMAGE:$IMAGE_TAG"'
            }
        }

        stage('Push Image') {
            when { expression { isRelease() } }
            steps {
                script {
                                        withDockerRegistry(credentialsId: 'docker', toolName: 'docker') {
                        sh 'docker push "$IMAGE:$IMAGE_TAG"'
                    }
                    env.IMAGE_DIGEST = sh(
                        script: '''docker inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$IMAGE:$IMAGE_TAG" | grep "^$IMAGE@" | head -n1 | cut -d@ -f2''',
                        returnStdout: true).trim()
                }
            }
        }

        stage('Sign Image (Cosign)') {
            when { expression { isRelease() } }
            steps {
                withDockerRegistry(credentialsId: 'docker', toolName: 'docker') {
                    withCredentials([
                        file(credentialsId: 'cosign-key', variable: 'COSIGN_KEY_FILE'),
                        string(credentialsId: 'cosign-password', variable: 'COSIGN_PASSWORD')
                    ]) {
                        sh 'cosign sign --yes --key "$COSIGN_KEY_FILE" "$IMAGE@$IMAGE_DIGEST"'
                        sh 'cosign public-key --key "$COSIGN_KEY_FILE" > cosign-check.pub && cosign verify --key cosign-check.pub "$IMAGE@$IMAGE_DIGEST" && rm -f cosign-check.pub'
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
            archiveArtifacts artifacts: 'trivy*.txt, trivy*.json, sbom*.json, dependency-check-report.*', allowEmptyArchive: true
            sh 'docker rmi "$IMAGE:$IMAGE_TAG" || true; docker image prune -f || true'
        }
        success {
            script {
                notifyDiscord(isRelease()
                    ? "THANH CONG: ${env.JOB_NAME} #${env.BUILD_NUMBER} - tag ${env.IMAGE_TAG}. Dev tu dong bo, prod cho SYNC tren Argo CD. ${env.BUILD_URL}"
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
