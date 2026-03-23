FROM alpine:3.20

RUN apk add --no-cache bash busybox-extras iproute2 iputils net-tools

SHELL ["/bin/bash", "-lc"]
ENV SHELL=/bin/bash

COPY init-web-service.sh /usr/local/bin/init-web-service.sh

RUN chmod +x /usr/local/bin/init-web-service.sh

ENV SERVICE_NAME=web-service
ENV SERVICE_PORTS=80\ 8000\ 8080
ENV SERVICE_BODY=web-net=10.4.1.1

CMD ["/usr/local/bin/init-web-service.sh"]
