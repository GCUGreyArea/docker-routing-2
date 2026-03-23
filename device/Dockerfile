FROM alpine:3.20

RUN apk add --no-cache bash curl iproute2 iputils net-tools netcat-openbsd python3

SHELL ["/bin/bash", "-lc"]
ENV SHELL=/bin/bash

COPY tunnel-relay.py /usr/local/bin/tunnel-relay.py
COPY device/init-device.sh /usr/local/bin/init-device.sh

RUN chmod +x /usr/local/bin/tunnel-relay.py /usr/local/bin/init-device.sh

CMD ["/usr/local/bin/init-device.sh"]
