# Keel links libc (libm and libc, nothing else) and needs glibc 2.38 or newer (it is built on
# Ubuntu 24.04), so the image is Debian trixie's slim base
# plus the one binary. No package is installed and no runtime sits beside it.
FROM debian:trixie-slim

COPY build/keel /usr/local/bin/keel

# The store lives here; mount a volume so it outlives the container.
WORKDIR /data
VOLUME ["/data"]
EXPOSE 8080

ENV PORT=8080
ENTRYPOINT ["/usr/local/bin/keel"]
