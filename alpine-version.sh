#!/bin/sh
# Source from a script that defines ROOT_DIR, then: docker build $(alpine_build_arg 8.3) ...
# Reads $ROOT_DIR/alpine-versions.env; prints nothing if the version is unlisted,
# so the ARG default in the Dockerfile applies.
alpine_build_arg() {
    key="ALPINE_$(printf '%s' "${1#php}" | cut -d- -f1 | tr . _)"
    val="$(grep "^${key}=" "$ROOT_DIR/alpine-versions.env" 2>/dev/null | cut -d= -f2)"
    [ -n "$val" ] && printf -- '--build-arg ALPINE_VERSION=%s' "$val"
    return 0
}
