FROM eclipse-temurin:17-jdk-alpine

ARG GATLING_VERSION=3.10.3
ENV GATLING_HOME=/opt/gatling

RUN apk add --no-cache curl bash

RUN curl -sL "https://repo1.maven.org/maven2/io/gatling/highcharts/gatling-charts-highcharts-bundle/${GATLING_VERSION}/gatling-charts-highcharts-bundle-${GATLING_VERSION}-bundle.zip" \
    -o /tmp/gatling.zip && \
    unzip /tmp/gatling.zip -d /opt && \
    mv /opt/gatling-charts-highcharts-bundle-${GATLING_VERSION} ${GATLING_HOME} && \
    rm /tmp/gatling.zip

ENV PATH=${GATLING_HOME}/bin:${PATH}

WORKDIR ${GATLING_HOME}

RUN mkdir -p user-files/simulations user-files/resources results

COPY src/ user-files/

ENTRYPOINT ["gatling.sh"]
CMD ["--simulation", "saleor.SaleorSimulation", "--results-folder", "/gatling/reports"]
