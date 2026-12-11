_GAT_VERSION="2.0.0"
_GAT_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/ghostty/theme.yml"

# ── Reset to Ghostty config defaults ─────────────────────────
_gat_reset() {
  printf '\e]110\e\\\e]111\e\\\e]112\e\\\e]104\e\\'
  if [[ -n "$TMUX" ]]; then
    tmux select-pane -P "bg=default"
  fi
}

# ── Locate a Ghostty theme file by name ──────────────────────
# Prints path on stdout. Returns 1 if not found.
_gat_find_theme() {
  local name="$1"
  local search_dirs=(
    "${XDG_CONFIG_HOME:-$HOME/.config}/ghostty/themes"
    "/Applications/Ghostty.app/Contents/Resources/ghostty/themes"
    "/usr/local/share/ghostty/themes"
    "/usr/share/ghostty/themes"
  )
  if [[ -n "$XDG_DATA_DIRS" ]]; then
    local dir
    for dir in ${(s/:/)XDG_DATA_DIRS}; do
      search_dirs+=("$dir/ghostty/themes")
    done
  fi
  local d
  for d in "${search_dirs[@]}"; do
    if [[ -f "$d/$name" ]]; then
      printf '%s' "$d/$name"
      return 0
    fi
  done
  return 1
}

# ── Parse a Ghostty theme file into OSC escape sequences ─────
# When skip_bg=1, background is omitted from OSC (for tmux pane-style usage).
_gat_parse_theme() {
  local theme_file="$1" skip_bg="${2:-0}"
  awk -v skip_bg="$skip_bg" '
    BEGIN { FS = " = " }
    /^foreground/   { printf "\\e]10;%s\\e\\\\", $2 }
    /^background/   { if (!skip_bg) printf "\\e]11;%s\\e\\\\", $2 }
    /^cursor-color/ { printf "\\e]12;%s\\e\\\\", $2 }
    /^palette/ {
      split($2, a, "=")
      printf "\\e]4;%s;%s\\e\\\\", a[1], a[2]
    }
  ' "$theme_file"
}

# ── Apply a theme ────────────────────────────────────────────
_gat_apply_theme() {
  local theme_name="$1" theme_file osc_seq

  theme_file=$(_gat_find_theme "$theme_name") || {
    printf 'ghostty-themes: theme "%s" not found\n' "$theme_name" >&2
    return 1
  }

  if [[ -n "$TMUX" ]]; then
    # Do not set the background inside tmux; this preserves Ghostty opacity.
    osc_seq=$(_gat_parse_theme "$theme_file" 1)
  else
    osc_seq=$(_gat_parse_theme "$theme_file" 0)
  fi

  # _gat_parse_theme returns printf-style escapes (for example \e]10;...).
  # Interpret them here so the terminal receives OSC sequences, not literals.
  printf '%b' "$osc_seq"
}

# Rex remote sessions do not necessarily set SSH_CONNECTION. The shared
# dotfiles are used on Linux Rex hosts, while the local machine is macOS.
# GAT_REMOTE=1/0 overrides this when a host does not follow that convention.
_gat_is_remote() {
  if [[ -n "${GAT_REMOTE+x}" ]]; then
    [[ "$GAT_REMOTE" == 1 ]]
  else
    [[ -n "$SSH_CONNECTION" || "$OSTYPE" == linux* ]]
  fi
}

_gat_apply_current_theme() {
  if _gat_is_remote; then
    _gat_apply_theme "$_GAT_REMOTE_THEME"
  fi
}

# ── Parse config and wrap ssh ────────────────────────────────
_gat_init() {
  if [[ ! -f "$_GAT_CONFIG" ]]; then
    return 0
  fi

  _GAT_REMOTE_THEME=$(awk -F'"' '/^remote_theme:/ { print $2 }' "$_GAT_CONFIG")

  [[ -n "$_GAT_REMOTE_THEME" ]] || return 0

  # Apply the theme for this shell. This is what makes Rex remote shells work.
  _gat_apply_current_theme

  # Ghostty may install its ssh wrapper after .zshrc. Wrap it only to restore
  # Ghostty's configured local theme after a direct SSH session exits.
  if (( $+functions[ssh] )); then
    functions[_gat_orig_ssh]="$functions[ssh]"
    functions[ssh]='{ _gat_orig_ssh "$@" } always { _gat_reset }'
  fi
}

# ── Auto-initialize, deferred to first prompt ────────────────
# Ghostty's shell integration injects its ssh wrapper via precmd
# after .zshrc finishes. Deferring ensures we can capture it.
_gat_deferred_init() {
  precmd_functions=(${precmd_functions:#_gat_deferred_init})
  _gat_init
  unfunction _gat_deferred_init 2>/dev/null
}
precmd_functions+=(_gat_deferred_init)
