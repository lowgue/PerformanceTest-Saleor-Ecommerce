FROM eclipse-temurin:17-jre-alpine

ARG JMETER_VERSION=5.6.3
ENV JMETER_HOME=/opt/apache-jmeter-${JMETER_VERSION}
ENV JMETER_BIN=${JMETER_HOME}/bin
ENV PATH=${JMETER_BIN}:${PATH}

RUN apk add --no-cache curl bash

RUN curl -sL "https://archive.apache.org/dist/jmeter/binaries/apache-jmeter-${JMETER_VERSION}.tgz" \
    | tar -xzf - -C /opt/

# Plugins Manager
RUN curl -sL "https://jmeter-plugins.org/get/" \
    -o ${JMETER_HOME}/lib/ext/jmeter-plugins-manager.jar

# Diretórios de trabalho
RUN mkdir -p /jmeter/tests /jmeter/results

WORKDIR /jmeter

ENTRYPOINT ["jmeter"]
CMD ["-h"]
