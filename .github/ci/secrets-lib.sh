# shellcheck shell=bash
# Shared by .github/ci/stub-secrets.sh, .github/ci/ci-check.sh and
# .githooks/pre-commit: how each nix/secrets file is protected. Keep in sync
# with nix/secrets/.gitattributes, which encrypts every file but the ones it
# lists.

# secrets_kind <file name>: "plain" (an unencrypted exception), "sops"
# (encrypted by sops itself) or "git-crypt" (everything else).
secrets_kind() {
  case $1 in
    .gitattributes | .sops.yaml) echo plain ;;
    secrets.yaml) echo sops ;;
    *) echo git-crypt ;;
  esac
}

# secrets_stub <file name>: the CI stub that replaces a git-crypt file.
secrets_stub() {
  printf '.github/ci/%s-stub.nix\n' "${1%.nix}"
}

# secrets_is_ciphertext: whether stdin starts with git-crypt's header.
secrets_is_ciphertext() {
  head -c 10 | cmp -s - <(printf '\0GITCRYPT\0')
}
