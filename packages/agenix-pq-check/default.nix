# `agenix-pq-check FILE COUNT [FILE COUNT...]` fails unless each age file is
# encrypted to exactly COUNT recipients, all post-quantum. age-inspect reads
# only the header, so no identity is needed.
{
  pkgs,
  inputs,
  flake,
}:
pkgs.writeShellApplication {
  name = "agenix-pq-check";
  runtimeInputs = [
    pkgs.age
    pkgs.jq
  ];
  text = ''
    if [ $# -eq 0 ] || [ $(($# % 2)) -ne 0 ]; then
      echo "usage: agenix-pq-check FILE COUNT [FILE COUNT...]" >&2
      exit 2
    fi
    status=0
    while [ $# -gt 0 ]; do
      file=$1 want=$2
      shift 2
      if ! info=$(age-inspect --json -- "$file" 2>&1); then
        echo "$file: not an age file: $info" >&2
        status=1
        continue
      fi
      # mlkem768x25519 is age1pq1, mlkem768p256tag age1tagpq1.
      classic=$(jq -r '[.stanza_types[] | select(. != "mlkem768x25519" and . != "mlkem768p256tag")] | join(" ")' <<<"$info")
      got=$(jq '.stanza_types | length' <<<"$info")
      pq=$(jq -r .postquantum <<<"$info")
      if [ -n "$classic" ] || [ "$pq" != yes ]; then
        echo "$file: classic stanzas: ''${classic:-none listed, but age-inspect says postquantum=$pq}" >&2
        status=1
      elif [ "$got" -ne "$want" ]; then
        echo "$file: $got recipients, secrets.nix lists $want; rekey it" >&2
        status=1
      fi
    done
    exit $status
  '';

  # A NixOS VM, so outside `checks`: CI's Pods have no KVM.
  passthru.vmTest = import ./vm-test.nix {
    inherit pkgs inputs flake;
  };
}
