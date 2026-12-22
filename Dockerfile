# A Keel-shaped app links libc (libm and libc, nothing else) and needs glibc 2.38 or newer (it is
# built on Ubuntu 24.04), so the image is Debian trixie's slim base
# plus the one binary. No package is installed and no runtime sits beside it.
#
# The desk is the default; for the status example pass the binary you built:
#   docker build --build-arg BINARY=build/signal -t signal .
FROM debian:trixie-slim

ARG BINARY=build/keel
COPY ${BINARY} /usr/local/bin/app

# The store lives here; mount a volume so it outlives the container.
WORKDIR /data
VOLUME ["/data"]
EXPOSE 8080

ENV PORT=8080
ENTRYPOINT ["/usr/local/bin/app"]
