# Imagen de cada nodo: PostgreSQL + extension pg_skiplist + herramientas de red (tc netem, ping)
FROM postgres:18.7
RUN apt-get update && \
    apt-get install -y --no-install-recommends build-essential postgresql-server-dev-18=$PG_VERSION iproute2 iputils-ping && \
    rm -rf /var/lib/apt/lists/*
WORKDIR /usr/src/pg_skiplist
COPY . .
RUN make && make install
