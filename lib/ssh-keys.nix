# The owner's SSH public keys. checks/ssh-keys parses each one, so a key
# pasted wrong, or an RSA key under 3072 bits, fails CI.
rec {
  # The default login key. Its private half lives only on mudd, at
  # ~/.ssh/id_mldsa44_ed25519, since 1Password cannot hold it.
  mldsa44 = "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVABI4JMBnbHz4mdVT8bhaGaVEGEaZeZPGgUbJq6f2EdSeucldhw2vRDMJUfpamsYssgn2/5x1Xdj6X+rlH8w6dLcLTTppIeHnfaLzKr2sEoIMJiIy8YMkvVXsrRVAub4E4wJ6FiPiQkmNWhTY27cwTn4ZZDLMusAob6RquN9wBhekfTg1oTPTsOLalSmOthWzeOtTFsYgwp5SmeeQgrmRToGruYldtX3w4IRJK23EBPkxt5plQxRIMyVnwqkAkXNn6QLDVsK4lOzjaiLlWZLStb4UkbuHD0N3A17WSMNUPDSxnZTMS5W6QVMbtzdVZenmOwDbpGreZe+rTVuAHgTXpXaDIgbw3kxhcly8Fntswei7+u+LXAmIHChDRsN4PX1JMN1zmQBa9ESq5QBBggfO4qYZgYxOQmBg3hto0xvDxRveyCUP9uf1EQ0G7gmrrPCivxch1asNWeQFSjYJRzmEHG5VOA96JSg0RaVX3Ahll0Z/hrzye4X7vphofRkM8mewRu+5lkcXrjEaFnU2dx/8i6XMKosxWR89ApahOwF02tKH5BG8pJYQwXhCwudTUQjX9Ocb2ixtSxDjkURl5tkrv1sIP2POuD0lzpbykp0L7ZIB0W92RNxi2OVKCSdgFua6Yu0RgdBihTph8Mc1CtWnpZo+p+Irm/qNVL9LZXCzE8pvJ2HzL1yTgB/gR61uqXdeWRBwmuq2g2Y2eg8Jpc8nmxLNwylhdSM8937dcwIWWOMrI7ZKYjenLcRYcaKV71BXoCqnRH0yErzsu2egmE8QrONVrn1lrrir3w1C84NPeFJbJNqh20u4u/6/dbz+zwDqtY5RJaepxbMTQXgws2fyYZ/WLDhD4cCNnDISx7tBit/4Ise50EgT77u6T1c2D1NjoChNoYEP6cjwuyEO8MXNkdD7xY18x8u8Dd71N4icbK8QjIKc/ybRIyzvLY+ScL/2jrsX9rEckvMM0g2CT6GJEnJFLwlnQpuIUuaR1hRUzxxMO54fb2Uev+As+6Uh+q1QCLqgWEVPikzAxvROgnVZztivxpfioWQnSVCdYi9fFUBPRKv0mn/THqNWz3pD8H8I2Jjne3AwoERg2msRp3XB4G43/MpJp9XAxyavKxUI/yBN+H1rFwOAEw2scsRwvNURfPFWR7UUZuW8eSilLeSsLjAVcBAWP88fW2J8h0EJgi5M2nVZo0NL1hKVYjhKw/J/EYvJm6L24qKKWkTxNlgW/JgquQtwwFKt/DdnypsTMvqUpvEbWM6qln9b8ZwLM5At+7KEvV7479XDT2BD2OFMaz6qnz2uCZo+9/of2PoxSwImkY3zUxqKG6hEfvfpBtx+hUd1smgyIHTfz5Rd581ojjPJ0qZy4hBlzKzkkm56+fNygdutpUfpBmsLTwBOmIQ2JinCfswBFxJLstfzZ3VOWliT/+5WfNs9tMaclBU3Ad+67mYT8fRS+8p3TMKpQt+dCtmtJGl1NKIWmJVUv2oUFmPSjWAXVsuN2dqISTaLSoxcljWfdVdVwGCE833K7gl7zfx/8QCrN9UkQzzh/mLlLXMYgk/ew4n64berymYU+jUD9x1AJVT213fCGo1ax0Ov7M3YWpRO7iQMuwyIRGeC4y13u5bZdD5M0PhqyeUK/i0HDW2rjzRQ2Hu20iOw2F4DayE0tStgMdADoIR1tJrL6onI3rE/zZUyODAn6dPA8beDeNuC1PxmWGRxhzoqa848PtxAxweKJdsF1wwYJ2gTOYiWgEUiBZ0pl/w06kJkBpWIXpdTLfJof8mTDzWYIwV4M whexy@mudd";

  # RSA-4096 in 1Password: GitHub authentication, git signing, logins from
  # every machine but mudd, and logins to the Macs, whose sshd lacks mldsa44.
  rsa = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQCyTMg4Qh1nfqUPKvbZoUUWr5O8rTOtQ5cdFc2mrQ6bfSAYrTGX8YOosK69oPd3xpD5CkQk+nK/8P9PYJaU1r6C7sLnT62oobkN8IDJH9TLZIiOjBZ5PoV0O7cWmkp+DlOBJjc60XdUXoR4hBGMilwWRhxCiGo8SquZfsscpLbH3NWLJwcMnyKh5/gff+636bXHbG+b+oGTkRYA/0VryZ8IJrZVt9MdDVpPEq5CZqLidlg/meP3jYVCHeYOBQL4LP6sskero+ekQGUgjqKL9aiZkWNBz1OsyVBUgIgKN6MhNFOQHt7zKaYgo1GhP7KYgos+LvaNxn8XlnHh6ABPLBGaa3HWIJWWm3CiA1MPW9803+dtTVP5moOviqUL/hs17gLyak7+CNKCKAra00j0H/p9NQMt6yFg9IYirVFiuoF+JaM7aGI+GZ68z3vt9ap3v2ruthePeAjtJXU3lxG+Zi0rzP26BstkEL2l4hU2xdKyNaYjhhnMKiAxT86V243ZRbhrPD7Mgx65UPPFNIhKW0tR0298ZQLRZ06aEhf3WIShYcJRxBUyWlljYvdIOqTDnhGR7RzUA78HFRvxhI828Y7GERjdalqRYwl2u90QwR9+myOv5/X4Kjtn0YGQQOQ/cKDjoa/BM8ljMag6V7A0YUYHVMmRIv7Ho6VwwnCJzSGTAw==";

  # 1Password's Ed25519 login and signing keys, which predate the two above.
  ed25519 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMdMvHl7VPzajwBjWw+pqcLatA42yWtQKiEPj/9VqI9i";
  ed25519Signing = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPIcI4E3boeSWD5+eb9K6Zotw7dxjjvHP60tBjoM0uYn";

  # What every NixOS and nix-darwin host authorizes for its primary user.
  authorized = [
    mldsa44
    rsa
    ed25519
  ];

  # The titles of the 1Password items above, which the 1Password agent
  # offers in this order and alone. 1Password skips a title that matches no
  # item without an error, so renaming an item takes it out of the agent.
  agentItems = [
    "MBP26-RSA4096"
    "MBP22-ECC"
  ];
}
