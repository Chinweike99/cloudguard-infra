pipeline {
    agent any

    environment {
        DOCKER_USER = "chinweike9"
        IMAGE_NAME  = "${DOCKER_USER}/cloudguard"
        IMAGE_TAG   = "build-${env.BUILD_NUMBER}"
        APP_EC2_IP  = "10.1.10.60"
        ALB_URL     = "http://amazonaws.com"
        SONAR_URL   = "http://sonarqube:9000"
    }

    stages {
        stage('1. Rust Lint & Code Quality Gate') {
            steps {
                dir('app') {
                    // Run clippy & tests inside official Rust container so host stays clean
                    sh '''
                    docker run --rm -v "$(pwd)":/usr/src/app -w /usr/src/app rust:1.83-slim-bookworm \
                      bash -c "rustup component add clippy && cargo clippy -- -D warnings && cargo test"
                    '''
                }
            }
        }

        stage('2. SonarQube Static Analysis') {
            steps {
                withCredentials([string(credentialsId: 'sonar-token', variable: 'SONAR_TOKEN')]) {
                    sh '''
                    docker run --rm --network cicd_default \
                      -v "$(pwd)/app":/usr/src/app \
                      sonarsource/sonar-scanner-cli \
                      -Dsonar.projectKey=cloudguard \
                      -Dsonar.sources=src \
                      -Dsonar.host.url=${SONAR_URL} \
                      -Dsonar.token=${SONAR_TOKEN} \
                      -Dsonar.qualitygate.wait=true
                    '''
                }
            }
        }

        stage('3. Build & Push Docker Image') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'dockerhub-creds', usernameVariable: 'USER', passwordVariable: 'PASS')]) {
                    dir('app') {
                        sh '''
                        echo "$PASS" | docker login -u "$USER" --password-stdin
                        docker build -t ${IMAGE_NAME}:${IMAGE_TAG} -t ${IMAGE_NAME}:latest .
                        docker push ${IMAGE_NAME}:${IMAGE_TAG}
                        docker push ${IMAGE_NAME}:latest
                        '''
                    }
                }
            }
        }

        stage('4. Deploy Across VPC Peering to Private EC2') {
            steps {
                sshagent(['app-ec2-ssh-key']) {
                    withCredentials([string(credentialsId: 'rds-database-url', variable: 'DB_URL')]) {
                        sh '''
                        scp -o StrictHostKeyChecking=no deploy/docker-compose.prod.yml ubuntu@${APP_EC2_IP}:/home/ubuntu/cloudguard/docker-compose.yml

                        ssh -o StrictHostKeyChecking=no ubuntu@${APP_EC2_IP} "
                          cd /home/ubuntu/cloudguard &&
                          export DOCKER_IMAGE=${IMAGE_NAME}:${IMAGE_TAG} &&
                          export DATABASE_URL='${DB_URL}' &&
                          docker compose pull &&
                          docker compose up -d
                        "
                        '''
                    }
                }
            }
        }

        stage('5. Verify ALB Health & Log Deployment') {
            steps {
                sh '''
                sleep 10
                curl -f ${ALB_URL}/health
                COMMIT_HASH=$(git rev-parse --short HEAD)
                curl -X POST ${ALB_URL}/deployments \
                  -H "Content-Type: application/json" \
                  -d "{\\"commit_hash\\":\\"${COMMIT_HASH}\\",\\"image_tag\\":\\"${IMAGE_TAG}\\",\\"environment\\":\\"production\\",\\"status\\":\\"success\\"}"
                '''
            }
        }
    }
}
