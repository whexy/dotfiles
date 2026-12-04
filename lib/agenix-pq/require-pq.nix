# #468's `age.requirePostQuantum`: a build that fails while any enabled secret
# has a recipient that is not post-quantum.
{
  lib,
  pkgs,
  name,
  package,
  secrets,
}:
pkgs.runCommand name { } ''
  status=0
  ${lib.concatMapStringsSep "\n" (s: ''
    _inspect_out="$(${lib.escapeShellArg "${package}/bin/age-inspect"} --json -- ${lib.escapeShellArg "${s.file}"})"
    if [[ ! "$_inspect_out" =~ \"postquantum\"[[:space:]]*:[[:space:]]*\"yes\" ]]; then
      echo "ERROR: age.secrets.${s.name} (${s.file}) does not use post-quantum encryption (age.requirePostQuantum = true)." >&2
      status=1
    fi
  '') secrets}
  if (( status != 0 )); then
    exit 1
  fi
  touch "$out"
''
