# Org tasks over OpenAI Secure MCP Tunnel

The [Home Manager module](../../modules/programs/org-mcp.nix) runs a private
stdio server with the pinned [tunnel client](../openai-mcp-tunnel-client/package.nix).
[XPS](../../modules/hosts/xps/xps.nix) enables live mode. Other hosts are
unchanged. Only run one client per tunnel. Each machine has a separate local file.

## Switch from the standalone install

The module reuses the service name, credentials, health socket and ChatGPT
plugin. Home Manager manages the service, login link and the existing
`org-mcp.service.d/live.conf` mount. The shared profile backs up pre-existing
regular files with the `.backup` suffix. The standalone login symlink must be
removed by disabling the old unit first. Check for previous backups before
switching. Leave the standalone sources available for rollback and private
initialization. Do not rerun their installer over managed units.

From the dotfiles root on XPS, build first. Disable the standalone unit once
before the first switch. If activation fails while the standalone files are
still installed, restore login startup with `systemctl --user enable --now org-mcp.service`.

```bash
nix build --no-link .#org-mcp
systemctl --user disable --now org-mcp.service
rebuild
systemctl --user restart org-mcp.service
systemctl --user status org-mcp.service
curl -fsS --noproxy '*' --unix-socket "$XDG_RUNTIME_DIR/org-mcp/health.sock" http://localhost/readyz
```

Check `systemctl --user cat org-mcp.service` for executables in the Nix store
and exactly one writable task mount. Ask Dot for a read-only list to verify
the existing plugin. No runtime symlinks under home are needed.

## New installations

Import `orgMcp` from `inputs.self.modules.homeManager` in the host's Home
Manager configuration. Set `orgMcp.enable = true;`. Demo mode is the default.
Use a dedicated [Secure MCP Tunnel](https://developers.openai.com/api/docs/guides/secure-mcp-tunnels)
and a restricted Tunnels Read + Use runtime key. Keep the tunnel private.
All authorized users of this tunnel share the same write access. The server
receives no per-user identity. Never reuse mail credentials.

```bash
nix build .#org-mcp --out-link result-org
./result-org/bin/org-mcp-manage demo
python3 nix/packages/org-mcp/credentials.py tunnel
```

The helper prompts locally for `tunnel-id` and `runtime-key` under
`$XDG_STATE_HOME/org-mcp` (normally `~/.local/state/org-mcp`). They remain
outside the checkout and store. Restart after rotating credentials.
The service skips startup when required files are missing.

After activation, add a private [custom MCP plugin](https://help.openai.com/en/articles/12584461-connecting-custom-mcp-servers-in-chatgpt)
using the dedicated tunnel. Test list, add, get and complete in both ChatGPT
and Dot against the demo under `~/.local/share/org-mcp/demo/notes/todo`.
Review the real file locally with `./result-org/bin/org-mcp-manage check`.
An explicit `prepare` adds missing IDs and the workflow. No activation step
creates or overwrites tasks. Set `orgMcp.demo = false;` and rebuild to use
`~/notes/todo/todo.org`. Restart the service after changing mode.

## Behavior

- `list_tasks` and `get_task` return untrusted task metadata and a revision.
  `add_task` appends a heading. `update_task`, `complete_task` and `reopen_task`
  require the latest revision and ID. States are TODO, WAITING and DONE.
- The server rereads under a directory lock and atomically exchanges files.
  Save edits in Emacs first. Refresh stale buffers after changes. If a race
  during exchange is reported, stop writes and reconcile the preserved
  `.org-mcp-*` sibling with the task file locally.
- The module leaves GitLab import off by default. To opt in, run
  `python3 nix/packages/org-mcp/credentials.py gitlab` with the numeric private
  project ID, allowed author ID and a dedicated token able to read and close
  issues. Set `orgMcp.gitlabInbox.enable = true;` and rebuild. The timer checks
  GitLab.com every two minutes. Use the label `org-inbox`, title prefix
  `[org] ` and an empty description or raw JSON with optional state, tags,
  priority, scheduled and deadline. Issues close after delivery, including
  in demo mode. Use only synthetic issues during tests.
- Disable the module with `orgMcp.enable = false;` and rebuild. Revoke the
  dedicated credentials and disconnect the plugin when retiring the service.
