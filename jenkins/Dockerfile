# Jenkins สำหรับ deploy AuraMatch -- เปิดโล่ง ไม่มี login (ใช้ในเครือข่ายปิดเท่านั้น)
FROM jenkins/jenkins:lts-jdk21

USER root
# docker CLI + buildx (ใช้ Docker daemon ของเครื่อง host ผ่าน /var/run/docker.sock)
COPY --from=docker:27-cli /usr/local/bin/docker /usr/local/bin/docker
COPY --from=docker/buildx-bin:latest /buildx /usr/libexec/docker/cli-plugins/docker-buildx
RUN apt-get update && apt-get install -y --no-install-recommends openssh-client git \
    && rm -rf /var/lib/apt/lists/*

# ติด plugin ไว้ใน image เลย -> server ไม่ต้องโหลด plugin เอง
RUN jenkins-plugin-cli --plugins workflow-aggregator git timestamper

# ข้าม setup wizard
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
COPY init.groovy.d/ /usr/share/jenkins/ref/init.groovy.d/
