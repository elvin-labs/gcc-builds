# Where GCC's own test suite runs: Debian 13, pinned by digest like the build
# environment, with DejaGnu and the locales the C++ library's tests ask for.
# There is no compiler in it; everything comes from the package.
FROM debian:13@sha256:db311a288aef4e4e0a3c2c1de9a948150774c7a16ac449fc117c899faff8902c

RUN apt-get update && apt-get install -y --no-install-recommends \
      dejagnu file locales make perl procps python3-pytest tzdata \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --uid 1000 --create-home tester
RUN for name in \
      aa_DJ.UTF-8 ar_SA.UTF-8 az_IR.UTF-8 ca_AD.UTF-8 de_DE.ISO-8859-1 \
      de_DE.ISO-8859-15 de_DE.UTF-8 en_GB.ISO-8859-1 en_HK.ISO-8859-1 \
      en_PH.ISO-8859-1 en_US.ISO-8859-1 en_US.ISO-8859-15 en_US.UTF-8 \
      es_ES.ISO-8859-1 es_ES.ISO-8859-15 es_MX.ISO-8859-1 fr_FR.ISO-8859-1 \
      fr_FR.ISO-8859-15 is_IS.ISO-8859-1 is_IS.UTF-8 it_IT.ISO-8859-15 \
      ja_JP.EUC-JP my_MM.UTF-8 pt_PT.ISO-8859-15 ru_RU.ISO-8859-5 ru_RU.UTF-8 \
      se_NO.UTF-8 ta_IN.UTF-8 zh_TW.UTF-8; do \
      localedef -i "${name%%.*}" -f "${name#*.}" "$name" || exit 1; done \
    && for name in de_DE en_PH es_MX fr_FR it_IT; do \
      localedef -i "$name" -f ISO-8859-1 "$name" || exit 1; done
