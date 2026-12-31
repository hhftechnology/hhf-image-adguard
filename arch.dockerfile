# Independently packaged, exact official release artifact; MIT provenance in PROVENANCE.md and LICENSE.
ARG GO_IMAGE=golang@sha256:d545147393d9f53226bb60624f0f53a6173493c9d3eb456ec800e15b9152036e
FROM ${GO_IMAGE} AS common
USER 0
FROM common AS probe
COPY build/health.go /tmp/health.go
RUN --network=none CGO_ENABLED=0 GOTOOLCHAIN=local go build -trimpath -ldflags='-s -w' -o /health /tmp/health.go
FROM common AS fetch-amd64
ADD --checksum=sha256:a0c599480f511178abec1fe1c05a7a7656a9772611618f1968243bd62ccabd2e https://github.com/AdguardTeam/AdGuardHome/releases/download/v1.0.3/AdGuardHome_linux_amd64.tar.gz /tmp/app
FROM common AS fetch-arm64
ADD --checksum=sha256:87ccc0d235f4d6b1746ca173d4df9e6badda0a03ff91c499c4bf6d2df78cee45 https://github.com/AdguardTeam/AdGuardHome/releases/download/v1.0.3/AdGuardHome_linux_arm64.tar.gz /tmp/app
FROM fetch-${TARGETARCH} AS assemble
RUN --network=none set -eux; mkdir -p /out/usr/local/bin /out/usr/share/licenses/app /out/etc/ssl/certs /out/tmp /tmp/unpack; chmod 1777 /out/tmp; tar -xzf /tmp/app --strip-components=2 -C /tmp/unpack; cp /tmp/unpack/AdGuardHome /out/usr/local/bin/; cp /tmp/unpack/LICENSE.txt /out/usr/share/licenses/app/; mkdir -p /out/adguard/etc /out/adguard/var /out/adguard/run; cp /etc/ssl/certs/ca-certificates.crt /out/etc/ssl/certs/; printf 'root:x:0:0:root:/root:/sbin/nologin\napp:x:1000:1000:App:/app:/sbin/nologin\n' > /out/etc/passwd; printf 'root:x:0:\napp:x:1000:\n' > /out/etc/group; mkdir -p /out/app; chown -R 1000:1000 /out/app /out/adguard/etc /out/adguard/var /out/adguard/run
COPY --from=probe /health /out/usr/local/bin/http-probe
COPY build/entrypoint.go /tmp/entrypoint.go
RUN --network=none CGO_ENABLED=0 GOTOOLCHAIN=local go build -trimpath -ldflags='-s -w' -o /out/usr/local/bin/entrypoint /tmp/entrypoint.go

FROM scratch
LABEL org.opencontainers.image.title="HHF adguard" org.opencontainers.image.version="1.0.3" org.opencontainers.image.licenses="GPL-3.0-only AND MIT"
ENV HOME=/app
COPY --from=assemble /out/ /
COPY licenses/upstream /usr/share/licenses/app/upstream-LICENSE
COPY LICENSE /usr/share/licenses/hhf-recipe/LICENSE
COPY --from=common /usr/local/go/LICENSE /usr/share/licenses/hhf-runtime/GO-LICENSE
COPY --from=common /usr/local/go/PATENTS /usr/share/licenses/hhf-runtime/GO-PATENTS
COPY --from=common /usr/share/doc/ca-certificates/copyright /usr/share/licenses/hhf-runtime/CA-CERTIFICATES-COPYRIGHT
USER 1000:1000
WORKDIR /adguard
VOLUME ["/adguard/etc","/adguard/var"]
EXPOSE 3000 5353/tcp 5353/udp
ENTRYPOINT ["/usr/local/bin/entrypoint"]
