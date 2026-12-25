# nix-packages

> [!IMPORTANT]
> This repository is intended for internal use. No guarantees are made regarding package availability or interface stability.
>
> We recommend cloning the repository and maintaining your own copy.

## Example of a package installation

```sh
# Fetch a tarball from GitHub
nix profile add 'github:hnjae/nix-packages#brave'

# Fetch with Git over HTTPS
nix profile add 'git+https://github.com/hnjae/nix-packages.git#brave'

# Fetch with Git over SSH (requires an SSH key registered with GitHub)
nix profile add 'git+ssh://git@github.com/hnjae/nix-packages#brave'
```

Unfree packages such as `obsidian` install the same way: the flake already allows unfree packages.
