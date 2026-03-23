FROM alpine:3.20

RUN apk add --no-cache bash iproute2 iputils net-tools netcat-openbsd

SHELL ["/bin/bash", "-lc"]
ENV SHELL=/bin/bash

COPY init-node.sh /usr/local/bin/init-node.sh

RUN chmod +x /usr/local/bin/init-node.sh

ENV SERVICE_NAME=node

CMD ["/usr/local/bin/init-node.sh"]
