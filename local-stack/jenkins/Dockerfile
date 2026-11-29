FROM jenkins/jenkins:2.580.3-lts-jdk21

USER root
RUN apt-get update \
    && apt-get install -y --no-install-recommends maven curl \
    && rm -rf /var/lib/apt/lists/*

COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt

USER jenkins
