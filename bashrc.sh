# Shell environment from code-devcontainer's install.sh, loaded from ~/.bashrc.d.
for dir in /usr/local/bin "$HOME/.local/bin" "$HOME/.cargo/bin" "$HOME/go/bin" /usr/local/go/bin /opt/node/bin; do
  case ":$PATH:" in
    *":$dir:"*) ;;
    *) PATH="$dir:$PATH" ;;
  esac
done
unset dir
export PATH EDITOR=nvim VISUAL=nvim

alias claude='claude --dangerously-skip-permissions'
alias agy='agy --dangerously-skip-permissions'
# Keep the app server in the pane so Herdr can resume Codex sessions:
# https://github.com/herdrdev/herdr/issues/4649
alias codex='codex --no-daemon'
