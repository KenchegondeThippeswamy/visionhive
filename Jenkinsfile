pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
    }

    tools {
        jdk 'openjdk-21'
        maven 'maven-3'
    }

    environment {
        NEXUS_URL = 'http://127.0.0.1:8081/nexus'
        SONARQUBE_URL = 'http://127.0.0.1:9000'
    }

    stages {
        stage('Checkout') {
            steps { checkout scm }
        }

        stage('Test and coverage gate') {
            steps {
                dir('auth-svc') {
                    sh 'mvn --batch-mode clean verify'
                }
            }
            post {
                always {
                    junit testResults: 'auth-svc/target/surefire-reports/*.xml', allowEmptyResults: true
                    archiveArtifacts artifacts: 'auth-svc/target/site/jacoco/**', allowEmptyArchive: true
                }
            }
        }

        stage('SonarQube analysis') {
            steps {
                dir('auth-svc') {
                    withSonarQubeEnv('sonarqube') {
                        sh 'mvn --batch-mode sonar:sonar'
                    }
                }
            }
        }

        stage('SonarQube quality gate') {
            steps {
                timeout(time: 10, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true
                }
            }
        }

        stage('Publish JaCoCo report') {
            steps {
                recordCoverage(
                    tools: [[parser: 'JACOCO', pattern: 'auth-svc/target/site/jacoco/jacoco.xml']],
                    id: 'jacoco',
                    name: 'JaCoCo Coverage',
                    qualityGates: [[threshold: 60.0, metric: 'LINE', baseline: 'PROJECT', criticality: 'FAILURE']]
                )
            }
        }

        stage('Publish to Nexus') {
            when { branch 'main' }
            steps {
                withCredentials([usernamePassword(credentialsId: 'nexus-publisher', usernameVariable: 'NEXUS_USERNAME', passwordVariable: 'NEXUS_PASSWORD')]) {
                    dir('auth-svc') {
                        sh '''#!/bin/sh
                            set +x
                            cat > "$WORKSPACE/auth-svc/.mvn-settings.xml" <<EOF
<settings><servers><server><id>nexus-releases</id><username>${NEXUS_USERNAME}</username><password>${NEXUS_PASSWORD}</password></server><server><id>nexus-snapshots</id><username>${NEXUS_USERNAME}</username><password>${NEXUS_PASSWORD}</password></server></servers></settings>
EOF
                            trap 'rm -f "$WORKSPACE/auth-svc/.mvn-settings.xml"' EXIT
                            mvn --batch-mode -s .mvn-settings.xml deploy -DskipTests
                        '''
                    }
                }
            }
        }

        stage('Deploy to Tomcat') {
            when { branch 'main' }
            steps {
                sh 'sudo /usr/local/sbin/deploy-auth-svc "$WORKSPACE/auth-svc/target/auth-svc.war"'
            }
        }
    }

    post {
        success { echo 'auth-svc passed tests, coverage, SonarQube quality gate and deployment stages.' }
    }
}
