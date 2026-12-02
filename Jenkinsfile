// job "auramatch-deploy" (สร้างอัตโนมัติจาก jenkins/init.groovy.d) -- กด Build Now แล้ว deploy main
pipeline {
  agent any
  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '30'))
  }
  environment {
    // local = Docker เครื่องเดียวกับ Jenkins ; ตั้งเป็น user@host ใน jenkins/docker-compose.yml เพื่อส่งทาง ssh
    DEPLOY_TARGET = "${env.DEPLOY_TARGET ?: 'local'}"
  }
  stages {
    stage('Info') {
      steps {
        sh 'git log -1 --oneline'
      }
    }
    stage('Build & Deploy') {
      steps {
        // build image (รัน npm test ใน Dockerfile ด้วย) แล้วรัน container auramatch-web
        sh 'REF=HEAD scripts/deploy.sh "$DEPLOY_TARGET"'
      }
    }
  }
}
