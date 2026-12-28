# The system to compare with: Debian 13's own g++ 14.2, and its lld.
FROM debian:13@sha256:db311a288aef4e4e0a3c2c1de9a948150774c7a16ac449fc117c899faff8902c

RUN apt-get update && apt-get install -y --no-install-recommends g++ gcc lld python3 \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /linkers/mold /linkers/lld \
    && ln -s /usr/bin/ld.lld /linkers/lld/ld.lld \
    && ln -s /mold/bin/mold /linkers/mold/ld.mold
