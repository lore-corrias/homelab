# Packages one docker/<host> folder as a doco-cd OCI artifact (doco.v1 layout).
# It is built with that folder as the context, so .doco-cd.yml and the stack
# folders land at the artifact root. The image holds no executables, so it can
# be built for any platform without emulation.
FROM scratch
COPY . /
