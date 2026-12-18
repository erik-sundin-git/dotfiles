{ inputs, ... }:
let
  # Every profile owns erik, the overlays and the Home Manager wiring, and
  # forwards the NixOS-side systemConstants.system to HM, so a host only sets
  # `systemConstants.system.host`. Laptops and desktops add one WM stack.
  # install-host names these modules in generated hosts (flake.installer below).
  mkProfile =
    type: imports:
    {
      config,
      lib,
      pkgsUnstable,
      ...
    }:
    {
      imports =
        with inputs.self.modules.nixos;
        [
          inputs.home-manager.nixosModules.home-manager
          nixpkgsOverlays
        ]
        ++ imports;
      systemConstants.system.type = type;

      users.users.${config.systemConstants.userName} = {
        isNormalUser = true;
        description = config.systemConstants.userName;
        extraGroups = [
          "networkmanager"
          "wheel"
        ];
        # commonConfig's sshd is key-only
        openssh.authorizedKeys.keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINLYub6F3p047lqIQgzoygdVEnohBMdrJe75tYx/ZuCT erik@nomad"
        ];
      };

      # claude-code comes from HM (homeManager.claudeCode, below)
      environment.systemPackages = [
        pkgsUnstable.codex
      ]
      # A GUI app
      ++ lib.optional (type != "server") pkgsUnstable.chatgpt;

      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;
      home-manager.backupFileExtension = "backup";
      # HM only activates users listed here; sharedModules alone creates none
      home-manager.users.${config.systemConstants.userName} = { };
      home-manager.sharedModules = [
        inputs.self.modules.homeManager.commonHome
        inputs.self.modules.homeManager.claudeCode
        {
          systemConstants = {
            inherit (config.systemConstants) system userName;
          };
        }
      ];
    };
in
{
  flake.installer.profiles = {
    laptopBaseProfile = {
      type = "laptop";
      label = "Laptop";
      order = 10;
    };
    desktopBaseProfile = {
      type = "desktop";
      label = "Desktop";
      order = 20;
    };
    serverProfile = {
      type = "server";
      label = "Server (headless)";
      order = 30;
      stacks = false;
    };
    vmProfile = {
      type = "desktop";
      label = "VM (XFCE, qemu guest agents)";
      order = 40;
      stacks = false;
    };
  };

  # Without a window manager: the host imports one stack (stacks/*-stack.nix).
  # Bluetooth only on real hardware, not in the VM or server profiles.
  flake.modules.nixos.laptopBaseProfile = mkProfile "laptop" (
    with inputs.self.modules.nixos;
    [
      commonDesktop
      bluetooth
    ]
  );

  flake.modules.nixos.desktopBaseProfile = mkProfile "desktop" (
    with inputs.self.modules.nixos;
    [
      commonDesktop
      bluetooth
    ]
  );

  flake.modules.nixos.vmProfile =
    { ... }:
    {
      imports = [
        (mkProfile "desktop" (
          with inputs.self.modules.nixos;
          [
            xfceStack
            commonDesktop
          ]
        ))
      ];

      services.qemuGuest.enable = true;
      services.spice-vdagentd.enable = true;
    };

  flake.modules.nixos.serverProfile =
    { ... }:
    {
      imports = [
        (mkProfile "server" (
          with inputs.self.modules.nixos;
          [
            commonConfig
            memory
          ]
        ))
      ];

      services.logind.settings.Login.HandleLidSwitch = "ignore";
      services.logind.settings.Login.HandleLidSwitchExternalPower = "ignore";

      systemd.sleep.settings.Sleep = {
        AllowSuspend = false;
        AllowHibernation = false;
        AllowSuspendThenHibernate = false;
      };

      programs.ssh.askPassword = "";

      documentation.nixos.enable = false;
    };
}
