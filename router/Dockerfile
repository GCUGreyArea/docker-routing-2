FROM alpine:3.20

RUN apk add --no-cache bash curl iproute2 iptables iputils net-tools python3

SHELL ["/bin/bash", "-lc"]
ENV SHELL=/bin/bash

COPY tunnel-relay.py /usr/local/bin/tunnel-relay.py
COPY router/init-router.sh /usr/local/bin/init-router.sh
COPY router/apply-routing.sh /usr/local/bin/apply-routing.sh
COPY router/default-routing.json /usr/local/etc/routing.json
COPY router/routing-config.example.json /usr/local/share/routing-config.example.json

RUN chmod +x \
  /usr/local/bin/tunnel-relay.py \
  /usr/local/bin/init-router.sh \
  /usr/local/bin/apply-routing.sh

CMD ["/usr/local/bin/init-router.sh"]
