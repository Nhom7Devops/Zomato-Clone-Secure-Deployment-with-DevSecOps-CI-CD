pipeline {
    agent any

    triggers { githubPush() }

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }

    tools {
        jdk 'jdk17'
        nodejs 'node16'
    }

    environment {
        SCANNER_HOME   = tool 'sonar-scanner'
        DOCKERHUB_USER = 'iamduy06'
        IMAGE          = "${DOCKERHUB_USER}/zomato"
    }

    stages {
        stage('Clean workspace') {
            steps { cleanWs() }
        }

        stage('Checkout from Git') {
            steps { checkout scm }
        }

        stage('SonarQube Analysis') {
            steps {
                withSonarQubeEnv('sonar-server') {
                    sh '$SCANNER_HOME/bin/sonar-scanner'
                }
            }
        }

        stage('Quality Gate') {
            steps {
                timeout(time: 10, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: false, credentialsId: 'Sonar-token'
                }
            }
        }

        stage('Install Dependencies') {
            steps { sh 'npm install' }
        }

        stage('OWASP FS Scan') {
            steps {
                withCredentials([string(credentialsId: 'nvd-api-key', variable: 'NVD_KEY')]) {
                    dependencyCheck additionalArguments: "--scan ./ --disableYarnAudit --disableNodeAudit --format ALL --nvdApiKey ${NVD_KEY}",
                                    odcInstallation: 'DP-Check'
                }
                dependencyCheckPublisher pattern: '**/dependency-check-report.xml'
            }
        }

        stage('Trivy FS Scan') {
            steps {
                sh 'trivy fs --severity HIGH,CRITICAL --format json -o trivyfs.json . || true'
                sh 'trivy fs --severity HIGH,CRITICAL . > trivyfs.txt || true'
            }
        }

        stage('Docker Build & Push') {
            steps {
                script {
                    withDockerRegistry(credentialsId: 'docker', toolName: 'docker') {
                        sh "docker build -t ${IMAGE}:${BUILD_NUMBER} -t ${IMAGE}:latest ."
                        sh "docker push ${IMAGE}:${BUILD_NUMBER}"
                        sh "docker push ${IMAGE}:latest"
                    }
                }
            }
        }

        stage('Trivy Image Scan') {
            steps {
                sh "trivy image --severity HIGH,CRITICAL --format json -o trivyimage.json ${IMAGE}:latest || true"
                sh "trivy image --severity HIGH,CRITICAL ${IMAGE}:latest > trivy.txt || true"
            }
        }

        stage('Deploy to container') {
            steps {
                sh 'docker rm -f zomato || true'
                sh "docker run -d --name zomato --restart unless-stopped -p 3000:3000 ${IMAGE}:latest"
            }
        }

        stage('Deploy to Kubernetes') {
            steps {
                sh 'kubectl apply -f k8s/'
                sh "kubectl set image deployment/zomato-deployment zomato=${IMAGE}:${BUILD_NUMBER} -n zomato"
                sh 'kubectl rollout status deployment/zomato-deployment -n zomato --timeout=120s'
            }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: 'trivy*.txt, trivy*.json, dependency-check-report.*', allowEmptyArchive: true
        }
        success {
            withCredentials([string(credentialsId: 'discord-webhook', variable: 'WEBHOOK')]) {
                sh '''curl -s -H "Content-Type: application/json" -d "{\\"content\\":\\"THANH CONG: ${JOB_NAME} #${BUILD_NUMBER} - ${BUILD_URL}\\"}" "$WEBHOOK"'''
            }
        }
        failure {
            withCredentials([string(credentialsId: 'discord-webhook', variable: 'WEBHOOK')]) {
                sh '''curl -s -H "Content-Type: application/json" -d "{\\"content\\":\\"THAT BAI: ${JOB_NAME} #${BUILD_NUMBER} - ${BUILD_URL}console\\"}" "$WEBHOOK"'''
            }
        }
    }
}