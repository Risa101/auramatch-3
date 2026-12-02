// job "auramatch-deploy" (สร้างอัตโนมัติจาก jenkins/init.groovy.d) ส่ง ENV และ DEPLOY_TARGET มา
pipeline {
  agent any
  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '30'))
  }
  stages {
    stage('Info') {
      steps {
        script { currentBuild.displayName = "#${env.BUILD_NUMBER} ${params.ENV}" }
        sh 'git log -1 --oneline'
      }
    }
    stage('Build & Deploy') {
      steps {
        // build image (รัน npm test ใน Dockerfile ด้วย) แล้วรัน container auramatch-<ENV>
        sh 'REF=HEAD scripts/deploy.sh "$ENV" "$DEPLOY_TARGET"'
      }
    }
  }
}
