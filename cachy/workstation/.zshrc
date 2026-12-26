# Personal CachyOS profile
typeset -U path fpath
export WORKSTATION_HOME="$HOME/.config/zain-workstation"
path=("$WORKSTATION_HOME/bin" "$HOME/.local/bin" "$HOME/bin" $path "$HOME/go/bin")
export SHELL=/usr/bin/zsh VISUAL=nvim EDITOR=nvim NVIM_APPNAME=workstation-nvim
export STARSHIP_CONFIG="$WORKSTATION_HOME/starship.toml"
export YAZI_CONFIG_HOME="$WORKSTATION_HOME/yazi"
export LG_CONFIG_FILE="$WORKSTATION_HOME/lazygit/config.yml"
export PLAY_HOME="$HOME/local/play"
export NAVI_PATH="$WORKSTATION_HOME/cheats"
if [[ -z ${GIT_CONFIG_COUNT-} ]]; then
    export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=include.path GIT_CONFIG_VALUE_0="$WORKSTATION_HOME/workstation.inc"
fi
# Native history shared by interactive panes. A leading space skips recording.
HISTFILE="${ZDOTDIR:-$HOME}/.zsh_history"
HISTSIZE=60000
SAVEHIST=50000
setopt EXTENDED_HISTORY SHARE_HISTORY HIST_IGNORE_SPACE HIST_IGNORE_DUPS
setopt HIST_EXPIRE_DUPS_FIRST HIST_FIND_NO_DUPS HIST_SAVE_NO_DUPS
bindkey -e

# Zinit loads local plugins only. Never clone repositories on shell startup.
typeset -gA ZINIT
ZINIT[HOME_DIR]="$HOME/.local/share/zain-workstation/zinit"
ZINIT[BIN_DIR]="$HOME/.local/share/zain-workstation/zinit/zinit.git"
ZINIT[PLUGINS_DIR]="$HOME/.local/share/zain-workstation/zinit/plugins"
export ZINIT_HOME="$HOME/.local/share/zain-workstation/zinit/zinit.git"
if [[ -r "$ZINIT_HOME/zinit.zsh" ]]; then
    source "$ZINIT_HOME/zinit.zsh"
fi
_load_local_plugin() {
    local dir="${ZINIT_HOME:h}/plugins/${1/\//---}"
    if (( $+functions[zinit] )) && [[ -d $dir ]]; then
        zinit light "$1"
    fi
}
_load_local_plugin zsh-users/zsh-completions
autoload -Uz compinit
compinit -i
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' menu no
[[ -n $LS_COLORS ]] && zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
_load_local_plugin Aloxaf/fzf-tab

# Terminal navigation. Let piped output stay plain and leave native commands alone.
export EZA_COLORS='di=38;2;120;169;255:ln=38;2;61;219;217:ex=38;2;66;190;101:uu=38;2;182;188;198:sn=38;2;61;219;217:ur=38;2;61;219;217:uw=38;2;241;194;27:ux=38;2;66;190;101:gm=38;2;241;194;27:ga=38;2;66;190;101:gd=38;2;255;126;182'
if (( $+commands[eza] )); then
    alias ll='eza --long --all --icons=auto --git --no-time --group-directories-first'
    alias lt='eza --tree --level=2 --icons=auto --git-ignore --group-directories-first'
    zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza --all --icons=always --color=always -- "$realpath"'
    zstyle ':fzf-tab:complete:__zoxide_z:*' fzf-preview 'eza --all --icons=always --color=always -- "$realpath"'
else
    alias ll='ls -al'
    zstyle ':fzf-tab:complete:cd:*' fzf-preview 'ls -A --color=always -- "$realpath"'
fi

# 12 result rows plus the prompt and border. Previews move below at 80 columns.
export FZF_DEFAULT_OPTS="--layout=reverse --border=rounded --info=inline --pointer=❯ --marker=+ --color=fg:#f2f4f8,fg+:#f2f4f8,bg+:#334665,hl:#3ddbd9,hl+:#3ddbd9,pointer:#78a9ff,marker:#be95ff,border:#78a9ff,prompt:#78a9ff,info:#b6bcc6,spinner:#3ddbd9 --preview-window='right,55%,<80(down,42%)' --bind=ctrl-/:toggle-preview"
zstyle ':fzf-tab:*' use-fzf-default-opts yes
if (( $+commands[fzf] )); then
    if (( $+commands[fd] )); then
        export FZF_DEFAULT_COMMAND='fd --type f --color never --exclude .git --exclude node_modules --exclude build --exclude target'
        export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
        export FZF_ALT_C_COMMAND='fd --type d --color never --exclude .git --exclude node_modules --exclude build --exclude target'
    fi
    export FZF_CTRL_T_OPTS="--height=15 --preview='bat --color=always --paging=never --line-range=:250 -- {}'"
    export FZF_ALT_C_OPTS="--height=15 --preview='eza --all --color=always --icons=always -- {}'"
    export FZF_CTRL_R_OPTS='--height=15 --no-preview'
    export _ZO_FZF_OPTS="$FZF_DEFAULT_OPTS --height=15 --preview='eza --all --color=always --icons=always -- {2..}'"
    eval "$(fzf --zsh)"
fi
if (( $+commands[zoxide] )); then
    eval "$(zoxide init zsh)"
fi
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey '^X^E' edit-command-line

# Ctrl+X then p inserts a recipe at the cursor. Only Enter runs it.
if (( $+commands[navi] && $+commands[fzf] )); then
    _workstation_recipe() {
        local recipe
        if recipe=$(command navi --print); then
            LBUFFER+="$recipe"
        fi
        zle reset-prompt
    }
    zle -N _workstation_recipe
    bindkey '^Xp' _workstation_recipe
fi

# Convenience views for JSON. Keep jq and yq themselves unchanged.
j4() {
    local -a opts=(--indent 4)
    [[ -t 1 && -z ${NO_COLOR:-} ]] && opts+=(-C)
    command jq "${opts[@]}" "$@"
}
y4() {
    (( $+commands[yq] )) || { print -u2 "Install go-yq"; return 1; }
    local -a opts=(-o=json -I=4)
    [[ -t 1 && -z ${NO_COLOR:-} ]] && opts+=(-C)
    command yq "${opts[@]}" "$@"
}

# Keep the standard cd, cat, find and ls commands.
alias wttr="curl wttr.in"
alias gst="git status"
alias gf="git fetch"
alias gp="git pull"
alias gpu="git push"
alias gl="git log"
alias gam="git commit -a -m"
alias gm="git commit -m"
alias subup="git submodule update --init --recursive --remote"
alias v="nvim"
alias t="tmux"
alias tl="tmux list-sessions"
alias ta="tmux attach-session"
alias yt="yt-dlp"

cx() {
    cd "$1" && ls -l
}

# Force the cluster indicator on outside Kubernetes projects. Off restores auto-detection.
kprompt() {
    case ${1:-toggle} in
        on) export SHOW_KUBE_CONTEXT=1 ;;
        off) unset SHOW_KUBE_CONTEXT ;;
        toggle) if [[ -n $SHOW_KUBE_CONTEXT ]]; then kprompt off; else kprompt on; fi ;;
        *) print -u2 'Usage: kprompt [on|off]'; return 2 ;;
    esac
}

if (( $+commands[starship] )); then
    eval "$(starship init zsh)"
fi
ZSH_AUTOSUGGEST_STRATEGY=(history)
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=#9da1a8'
_load_local_plugin zsh-users/zsh-autosuggestions
_load_local_plugin zsh-users/zsh-syntax-highlighting
unfunction _load_local_plugin

# One banner per fresh local terminal. Skip panes, nested shells and zsh -c.
if [[ -o interactive && -t 0 && -t 1 && -z $ZSH_EXECUTION_STRING &&
      -z $TMUX && -z $SSH_CONNECTION && -z $WORKSTATION_FETCH_SHOWN &&
      $TERM != dumb && $TERM_PROGRAM != vscode && -z $NVIM ]] && (( $+commands[fastfetch] )); then
    export WORKSTATION_FETCH_SHOWN=1
    if [[ -r "$WORKSTATION_HOME/fastfetch/config.jsonc" ]]; then
        fastfetch --config "$WORKSTATION_HOME/fastfetch/config.jsonc"
    fi
fi

# Use y from a shell to follow Yazi's last directory. Q leaves cwd untouched.
y() {
    (( $+commands[yazi] )) || { print -u2 "Yazi missing. Install the yazi package first."; return 1; }
    local tmp dest rc=0
    tmp=$(mktemp "${TMPDIR:-/tmp}/yazi.XXXXXXXX") || return 1
    {
        command yazi "$@" --cwd-file="$tmp" || rc=$?
        if (( rc == 0 )) && [[ -s $tmp ]]; then
            dest=$(<"$tmp")
            [[ -z $dest || $dest == "$PWD" ]] || builtin cd -- "$dest" || rc=$?
        fi
    } always {
        command rm -f -- "$tmp"
    }
    return $rc
}
