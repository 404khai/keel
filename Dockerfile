# Keel needs no libc, no shell and no CA store: the image is the binary.
FROM scratch

COPY build/keel /keel

# The store lives here; mount a volume so it outlives the container.
WORKDIR /data
VOLUME ["/data"]
EXPOSE 8080

# Run unprivileged (1100:1100) — pass --user if your volume needs a different owner.
USER 1100:1100

ENV PORT=8080
ENTRYPOINT ["/keel"]
