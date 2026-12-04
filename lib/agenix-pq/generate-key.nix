# #468's key generation: an `age-keygen -pq` identity at `path` (0600) and
# its recipient at `publicKeyPath` (0644), each written only when missing.
{
  lib,
  pkgs,
  package,
  path,
  publicKeyPath,
  verbose,
}:
let
  inherit (lib) escapeShellArg optionalString;
  coreutils = "${pkgs.coreutils}/bin";
  keygen = escapeShellArg "${package}/bin/age-keygen";
in
''
  _agenix_key=${escapeShellArg (toString path)}
  _agenix_pub=${escapeShellArg (toString publicKeyPath)}
  if [[ ! -s "$_agenix_key" ]]; then
    ${optionalString verbose ''echo "[agenix] generating post-quantum age key at $_agenix_key..."''}
    _agenix_key_dir="$(${coreutils}/dirname -- "$_agenix_key")"
    ${coreutils}/mkdir -p -- "$_agenix_key_dir"
    _agenix_tmp_key="$(
      umask 077
      ${coreutils}/mktemp "$_agenix_key_dir/.agenix-key.XXXXXXXXXX"
    )"
    if ! (
      umask 077
      ${keygen} -pq > "$_agenix_tmp_key" 2>/dev/null
    ) || ! ${coreutils}/chmod -- 0600 "$_agenix_tmp_key"; then
      ${coreutils}/rm -f -- "$_agenix_tmp_key"
      exit 1
    fi
    if [[ ! -s "$_agenix_key" ]]; then
      ${coreutils}/mv -f -- "$_agenix_tmp_key" "$_agenix_key"
    else
      ${coreutils}/rm -f -- "$_agenix_tmp_key"
    fi
  fi
  if [[ -s "$_agenix_key" && ! -s "$_agenix_pub" ]]; then
    _agenix_pub_dir="$(${coreutils}/dirname -- "$_agenix_pub")"
    ${coreutils}/mkdir -p -- "$_agenix_pub_dir"
    _agenix_tmp_pub="$(${coreutils}/mktemp "$_agenix_pub_dir/.agenix-pub.XXXXXXXXXX")"
    if ${keygen} -y -- "$_agenix_key" > "$_agenix_tmp_pub" \
      && ${coreutils}/chmod -- 0644 "$_agenix_tmp_pub"; then
      ${coreutils}/mv -f -- "$_agenix_tmp_pub" "$_agenix_pub"
    else
      ${coreutils}/rm -f -- "$_agenix_tmp_pub"
      exit 1
    fi
  fi
''
