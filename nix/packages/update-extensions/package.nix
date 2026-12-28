{
  writeShellApplication,
  curl,
  git,
  jq,
  ungoogled-chromium,
  unzip,
}:

# Refreshes nix/packages/chromium-extensions/extensions.json from the Chrome Web
# Store and GitHub releases. Prints one line per change on stdout; progress goes
# to stderr. Exits non-zero if any extension failed, after updating the rest.
# Run from inside the repo: `nix run .#update-extensions`.
writeShellApplication {
  name = "update-extensions";
  runtimeInputs = [
    curl
    git
    jq
    unzip
  ];
  text = ''
    file=$(git rev-parse --show-toplevel)/nix/packages/chromium-extensions/extensions.json
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT

    # Where a URL redirects to, without following it; fails if it doesn't
    redirect() {
      local to
      to=$(curl -fsS --retry 3 -m 60 -o /dev/null -w '%{redirect_url}' "$1") || return 1
      [[ "$to" == https://* ]] && echo "$to"
    }

    # Both print the updated entry. errexit is off in functions called from
    # `if`, so every step returns explicitly.
    update_crx() {
      local entry=$1 id latest url prefetch path hash version rc=0
      id=$(jq -r .id <<<"$entry") || return 1
      latest=$(jq -r '.latest // ""' <<<"$entry") || return 1
      if [[ -z "$latest" ]]; then
        # The Web Store only offers versions that run on prodversion
        latest="https://clients2.google.com/service/update2/crx?response=redirect&prodversion=${ungoogled-chromium.version}&acceptformat=crx2,crx3&x=id%3D$id%26uc"
      fi
      url=$(redirect "$latest") || return 1
      if [[ "$url" == "$(jq -r .url <<<"$entry")" ]]; then
        echo "$entry"
        return 0
      fi

      prefetch=$(nix store prefetch-file --json --name "$id.crx" "$url") || return 1
      path=$(jq -r .storePath <<<"$prefetch") || return 1
      hash=$(jq -r .hash <<<"$prefetch") || return 1
      # Same file behind a new URL: keep the entry
      if [[ "$hash" == "$(jq -r .hash <<<"$entry")" ]]; then
        echo "$entry"
        return 0
      fi
      # unzip exits 1 (a warning) because of the .crx header before the zip
      unzip -p "$path" manifest.json >"$tmp/$id.manifest" 2>/dev/null || rc=$?
      [[ "$rc" -le 1 ]] || return 1
      version=$(jq -er .version "$tmp/$id.manifest") || return 1
      jq --arg v "$version" --arg u "$url" --arg h "$hash" \
        '.version = $v | .url = $u | .hash = $h' <<<"$entry"
    }

    update_ublock() {
      local entry=$1 url version prefetch
      url=$(redirect https://github.com/gorhill/uBlock/releases/latest) || return 1
      version=''${url##*/}
      if [[ "$version" == "$(jq -r .version <<<"$entry")" ]]; then
        echo "$entry"
        return 0
      fi
      prefetch=$(nix store prefetch-file --json --unpack \
        "https://github.com/gorhill/uBlock/releases/download/$version/uBlock0_$version.chromium.zip") || return 1
      jq --arg v "$version" --arg h "$(jq -r .hash <<<"$prefetch")" \
        '.version = $v | .hash = $h' <<<"$entry"
    }

    # On failure, keep the old entry and leave a marker
    run() {
      local fn=$1 entry=$2 out=$3 name=$4
      if ! "$fn" "$entry" >"$out"; then
        echo "FAILED: $name" >&2
        echo "$entry" >"$out"
        touch "$tmp/failed"
      fi
    }

    count=$(jq '.crx | length' "$file")
    for ((i = 0; i < count; i++)); do
      entry=$(jq -c ".crx[$i]" "$file")
      run update_crx "$entry" "$tmp/$i.json" "$(jq -r .name <<<"$entry")" &
    done
    run update_ublock "$(jq -c .ublockOrigin "$file")" "$tmp/ublock.json" "uBlock Origin" &
    wait

    for ((i = 0; i < count; i++)); do cat "$tmp/$i.json"; done |
      jq -s --slurpfile u "$tmp/ublock.json" '{ crx: ., ublockOrigin: $u[0] }' >"$tmp/new.json"

    jq -rn --slurpfile o "$file" --slurpfile n "$tmp/new.json" '
      def all: [.crx[], (.ublockOrigin + { name: "uBlock Origin" })];
      [$o[0] | all, ($n[0] | all)] | transpose[]
      | select(.[0] != .[1])
      | "\(.[1].name): \(.[0].version) -> \(.[1].version)"'
    if cmp -s "$file" "$tmp/new.json"; then
      echo "extensions: unchanged" >&2
    else
      cat "$tmp/new.json" >"$file"
    fi

    [[ ! -e "$tmp/failed" ]]
  '';
}
