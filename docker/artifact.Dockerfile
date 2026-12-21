# Packages one docker/<host> folder as a doco-cd OCI artifact (doco.v1 layout).
# It is built with docker/ as the context and keeps the folder's path, so the
# artifact has the same layout as the repository: docker/<host>/.doco-cd.yml
# and docker/<host>/<stack>/. doco-cd finds the deploy config there through
# DEPLOY_CONFIG_BASE_DIR, the same setting it uses for the local Git source.
# The image holds no executables, so it can be built for any platform without
# emulation.
FROM scratch
ARG HOST
COPY ${HOST} /docker/${HOST}
