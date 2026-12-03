{ pkgs, lib, ... }:
{
  name = "deviceTree";
  meta = {
    inherit (pkgs.limine.meta) maintainers;
  };

  nodes.machine =
    { ... }:
    {
      virtualisation.useBootLoader = true;
      virtualisation.useEFIBoot = true;

      boot.loader.efi.canTouchEfiVariables = true;
      boot.loader.limine.enable = true;
      boot.loader.limine.efiSupport = true;
      boot.loader.timeout = 0;

      # A dummy blob is enough here: checking that it is installed and referenced
      # avoids booting a generation with a device tree QEMU does not provide.
      specialisation.withDeviceTree.configuration = {
        hardware.deviceTree.enable = true;
        hardware.deviceTree.name = "dummy.dtb";
        hardware.deviceTree.package = lib.mkForce (
          pkgs.runCommand "dummy-devicetree-package" { } ''
            mkdir -p $out
            cp ${pkgs.emptyFile} $out/dummy.dtb
          ''
        );
        boot.loader.limine.installDeviceTree = true;
      };
    };

  testScript =
    { nodes, ... }:
    let
      withDeviceTree = nodes.machine.specialisation.withDeviceTree.configuration.system.build.toplevel;
    in
    ''
      def menu_entry(title):
          config = machine.succeed("cat /boot/limine/limine.conf")
          return config.split(f"\n{title}\n", 1)[1].split("\n/", 1)[0]

      machine.start()
      machine.wait_for_unit("multi-user.target")

      with subtest('The devicetree is installed and referenced by its entry'):
          entry = menu_entry("///withDeviceTree")
          assert any(
              line.startswith("dtb_path: boot():/limine/dtbs/")
              and line.split("#", 1)[0].endswith("-dummy-devicetree-package-dummy.dtb")
              for line in entry.splitlines()
          ), entry
          assert "dtb_path" not in menu_entry("///Default")
          installed = machine.succeed("find /boot/limine/dtbs -type f -name '*dummy.dtb'").split()
          assert len(installed) == 1, installed

      with subtest('Switching to the specialisation updates the stable entry'):
          machine.succeed("${withDeviceTree}/bin/switch-to-configuration boot")
          assert "dtb_path" in menu_entry("/NixOS")
    '';
}
