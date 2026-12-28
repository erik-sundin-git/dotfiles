{
  writeShellApplication,
  libsecret,
  python3,
}:

# Command line access to the Bokio bookkeeping API (docs.bokio.se), mostly
# read-only: see bokio.py. The token and company id come from gnome-keyring.
writeShellApplication {
  name = "bokio";
  runtimeInputs = [
    libsecret
    python3
  ];
  text = ''
    exec python3 -I ${./bokio.py} "$@"
  '';
}
