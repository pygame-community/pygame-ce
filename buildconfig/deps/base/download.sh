# Download helper for the dependency build scripts.
#
# Source this from a build script after it has cd'd into its own directory:
#
#     source ../download.sh
#     pg_download https://example.com/foo-1.0.tar.gz foo-1.0.tar.gz
#
# pg_download URL FILENAME downloads URL to ./FILENAME.
#
# If PG_DOWNLOAD_DIR is set, archives are cached in that directory, and are
# only downloaded if they aren't already there. The cached archive is then
# copied into the current directory. It is copied rather than symlinked
# because some scripts decompress archives in place with unxz, which skips
# symlinks (and would otherwise destroy the cached copy). The calling script
# still verifies the copy against its .sha512 file; if a cached archive is
# corrupt, delete it from PG_DOWNLOAD_DIR.

pg_download() {
    local url=$1
    local filename=$2

    if [ -z "${PG_DOWNLOAD_DIR:-}" ]; then
        curl -sL --retry 10 $url > $filename
        return
    fi

    local cached="$PG_DOWNLOAD_DIR/$filename"
    if [ -e "$cached" ]; then
        echo "Using cached $filename"
    else
        mkdir -p "$PG_DOWNLOAD_DIR"
        # Download to a temporary name, so that an interrupted or failed
        # download never leaves a partial archive in the cache.
        curl -fsSL --retry 10 "$url" -o "$cached.tmp"
        mv "$cached.tmp" "$cached"
    fi
    cp "$cached" "$filename"
}
