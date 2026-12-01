pkgs: {
  packages = with pkgs; [
    rust-bin.stable."1.100.1".default
    rust-analyzer
  ];
}
