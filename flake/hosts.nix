{lib, ...}: let
  isDarwin = arch: (lib.systems.elaborate arch).isDarwin;
  isLinux = arch: (lib.systems.elaborate arch).isLinux;
  mkHost = {
    arch ? "x86_64-linux",
    user ? "nemo",
    domestic ? true,
    determinate ? false,
    platform ? "native", # for linux. "native" "wsl" ... for nixos, "generic" for non-nixos
    trusted ? false,
    user-pubkey ? null,
    authorized-hosts ? null, # null defaults to all trusted hosts with a user-pubkey
    extra-authorized-keys ? [],
    age-recipient ? null,
    public ? false,
  }: {
    inherit arch user domestic determinate platform trusted user-pubkey authorized-hosts extra-authorized-keys age-recipient public;
    isDarwin = isDarwin arch;
    isLinux = isLinux arch;
  };
  hosts = {
    "nb-d01" = mkHost {
      arch = "aarch64-darwin";
      determinate = true;
      trusted = true;
      user-pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAcHLcF1e4Ajy3J6mSX67FIUVN736GhFDViiTwAFDEmo nemo@nb-d01";
      age-recipient = "age1jh9zeajeu9mxw3sakfcqd7eau2kvf07r82ev9tsmz4jqz962w56q2xwvuq";
    };
    "dt-w01" = mkHost {
      platform = "wsl";
      trusted = true;
      user-pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFmKIHSNffGDt7/rf4ADMV6acXwndDh9FU8JYj2ouIDt nemo@dt-w01";
      age-recipient = "age1p73za2fx80h3wtwv5wl8atd2eslf50m94c0dy9zl2pls94yumavqg8t4cu";
    };
    "sg-x01" = mkHost {
      determinate = true;
      domestic = false;
      platform = "generic";
      public = true;
      user-pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINrombbCPY6UThxf7LIWk8IC26L5f5POpbnGQDKegh33 nemo@sg-x01";
      age-recipient = "age1xfkzdpdpcq00y5kutfgw0uawqekv26h4e6hnvgdnxs7vd20esylq5fqwnk";
    };
    "ISKmini" = mkHost {
      determinate = true;
      platform = "generic";
      trusted = true;
      user-pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMMK65UVVsrwtmUp7JWDNNo1orqVw5ssLJ3V9Z+LSrUy nemo@ISKmini";
      age-recipient = "age1hpxzzyr5vydmv226raadtdc9maf6j7ffnepqwpehsm86g2sxeqfsr44n02";
    };
    # hosts: more hosts here
  };
  trusted-hosts = lib.filterAttrs (_: cfg: cfg.trusted && cfg.user-pubkey != null) hosts;
  user-pubkeys = lib.mapAttrsToList (_: cfg: cfg.user-pubkey) trusted-hosts;
  authorized-keys-for = hostname: let
    host-cfg = hosts.${hostname};
    allowed-hosts =
      if host-cfg.authorized-hosts == null
      then builtins.attrNames trusted-hosts
      else host-cfg.authorized-hosts;
    resolve-host-key = target: let
      target-cfg = assert lib.assertMsg (hosts ? ${target}) "hosts.${hostname}.authorized-hosts references unknown host '${target}'";
        hosts.${target};
    in
      assert lib.assertMsg (target-cfg.user-pubkey != null) "hosts.${hostname}.authorized-hosts references host '${target}' without user-pubkey";
        target-cfg.user-pubkey;
  in
    lib.unique ((map resolve-host-key allowed-hosts) ++ host-cfg.extra-authorized-keys);
in {
  flake = {inherit hosts user-pubkeys authorized-keys-for;};
  systems = lib.unique (lib.catAttrs "arch" (builtins.attrValues hosts));
}
