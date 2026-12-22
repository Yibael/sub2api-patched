# The upstream entrypoint drops privileges first. Only the mounted program directory
# is writable; the image binary remains the immutable rescue copy.
RUN apk add --no-cache curl && mkdir -p /app/bin && chown sub2api:sub2api /app/bin
COPY --chmod=0755 deploy/patched-start.sh /app/patched-start.sh
ENTRYPOINT ["/app/docker-entrypoint.sh", "/app/patched-start.sh"]
CMD ["/app/sub2api"]

HEALTHCHECK --interval=30s --timeout=10s --start-period=10s --retries=3 \
    CMD curl -f http://localhost:${SERVER_PORT:-8080}/health || exit 1
