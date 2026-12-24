#!/bin/bash

# Run the unit tests in a container: only podman is needed.
#   tests/unit/run.sh        Debian 13
#   tests/unit/run.sh 12     this Debian release only

set -e

root=$(cd "$(dirname "$0")/../.." && pwd)
versions=("$@")
if [ ${#versions[@]} -eq 0 ]; then
    versions=(13)
fi

for version in "${versions[@]}"; do
    echo "== Debian ${version}"
    # Read-only source. The tests run from a private copy, a non-root user must read it.
    podman run --rm --security-opt label=disable --volume "${root}:/src:ro" --workdir /tmp \
        --env NS8_UNIT_CONTAINER=1 --env DEBIAN_FRONTEND=noninteractive \
        "docker.io/library/debian:${version}-slim" \
        sh -c 'apt-get update -qq >/dev/null &&
            apt-get install -y -qq --no-install-recommends bats jq util-linux >/dev/null &&
            install -d -m 755 /tmp/t &&
            cp -r /src/ns8-cluster-updater.sh /src/tests/unit /tmp/t/ &&
            chmod -R a+rX /tmp/t &&
            cd /tmp/t &&
            SCRIPT=/tmp/t/ns8-cluster-updater.sh FAKES=/tmp/t/unit/fakes exec bats unit'
done
