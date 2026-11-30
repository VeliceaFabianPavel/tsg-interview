# The Dispatch account server as a small, unprivileged container.
#
#   docker build -t dispatch-server server/
#   docker run -p 8787:8787 -v dispatch-data:/var/lib/dispatch \
#     -e DISPATCH_RP_ID=example.com -e DISPATCH_ORIGINS=https://example.com \
#     dispatch-server
#
# To serve the web app as well, mount a Flutter web build and point
# DISPATCH_WEB_ROOT at it (see the "Running the server" chapter of the manual).

FROM dart:stable AS build
WORKDIR /src
# The server links the system SQLite (see pubspec.yaml), so the build needs
# its development package.
RUN apt-get update \
 && apt-get install -y --no-install-recommends libsqlite3-dev \
 && rm -rf /var/lib/apt/lists/*
COPY pubspec.yaml pubspec.lock ./
RUN dart pub get
COPY analysis_options.yaml ./
COPY bin bin
COPY lib lib
RUN dart build cli -t bin/server.dart -o /out

FROM debian:bookworm-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends libsqlite3-0 \
 && rm -rf /var/lib/apt/lists/* \
 # The SQLite package looks for "libsqlite3.so"; the runtime package ships
 # only the versioned file.
 && ln -s "$(ldconfig -p | awk '/libsqlite3\.so\.0/ {print $NF; exit}')" /usr/local/lib/libsqlite3.so \
 && ldconfig \
 && useradd --system --uid 10001 --home-dir /var/lib/dispatch --shell /usr/sbin/nologin dispatch \
 && mkdir -p /var/lib/dispatch \
 && chown dispatch:dispatch /var/lib/dispatch \
 && chmod 700 /var/lib/dispatch
COPY --from=build /out/bundle /opt/dispatch

USER dispatch
ENV DISPATCH_HOST=0.0.0.0 \
    DISPATCH_PORT=8787 \
    DISPATCH_DB=/var/lib/dispatch/dispatch.db
EXPOSE 8787
VOLUME ["/var/lib/dispatch"]
# /bin/sh in Debian is dash, which has no /dev/tcp: use bash.
HEALTHCHECK --interval=30s --timeout=3s CMD ["/bin/bash", "-c", "exec 3<>/dev/tcp/127.0.0.1/8787"]
ENTRYPOINT ["/opt/dispatch/bin/server"]
