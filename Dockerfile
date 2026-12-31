# The build environment: Debian 13, pinned by digest (a list for amd64 and arm64).
FROM debian:13@sha256:db311a288aef4e4e0a3c2c1de9a948150774c7a16ac449fc117c899faff8902c

RUN apt-get update && apt-get install -y --no-install-recommends \
      bison bzip2 ca-certificates curl file flex g++ gawk gcc gpg gpgv m4 make \
      patch perl python3 rsync xz-utils \
    && rm -rf /var/lib/apt/lists/*
