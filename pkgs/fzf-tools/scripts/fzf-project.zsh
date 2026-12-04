#!/usr/bin/env zsh
# Copyright (c) 2026 Illia Danko
#

# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:

# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.

# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#

# Search for and navigate projects in the file system.
# Requirements: "zsh", "fzf", "fd", "xargs", "dirname", "awk", "sort", "tput", "eza".

: ${FZF_PROJECTS_ROOT_DIRECTORY:="$HOME"}
: ${FZF_PROJECTS_SEARCH_PATTERN:='^\.git(hub)?$|^\.hg$|^\.bzr$|^\.svn$'}
: ${FZF_PROJECTS_FD_IGNORE_FILTER:="--exclude 'vendor' --exclude 'deps' --exclude 'node_modules' --exclude 'dist' --exclude 'venv' --exclude 'elm-stuff' --exclude '.clj-kondo' --exclude '.lsp' --exclude '.cpcache' --exclude '.ccls-cache' --exclude '_build' --exclude '.elixir_ls' --exclude '.cache'"}
: ${FZF_PROJECTS_PREVIEW_FZF_SETTINGS:="nohidden|hidden,down"}
: ${FZF_PROJECTS_PREVIEW_COLUMNS_THRESHOLD:="140"}
: ${FZF_PROJECTS_HEIGHT:="40%"}
: ${FZF_PROJECTS_PROMPT:='Projects> '}
: ${FZF_PROJECTS_KEY:='^g'}
: ${FZF_PROJECTS_HISTORY_FILE:="${XDG_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}}/fzf_project/history"}
: ${FZF_PROJECTS_HISTORY_COUNT:="7"}

function _fzf_projects_redraw_prompt {
    local precmd
    for precmd in $precmd_functions; do
        $precmd
    done
    zle reset-prompt
}
zle -N _fzf_projects_redraw_prompt

function _fzf_projects_preview_window {
    local states=("${(s[|])FZF_PROJECTS_PREVIEW_FZF_SETTINGS}")
    if (( ${#states[@]} != 2 )); then
        echo "${FZF_PROJECTS_PREVIEW_FZF_SETTINGS}"
        return
    fi
    local cols="${COLUMNS:-$(tput cols 2>/dev/null || echo 80)}"
    (( cols < FZF_PROJECTS_PREVIEW_COLUMNS_THRESHOLD )) && echo "${states[2]}" || echo "${states[1]}"
}

function _fzf_projects_find_git_dirs {
    if [[ -n "${FZF_PROJECTS_CMD-}" ]]; then
        local -a custom_cmd=(${(Q)${(Z+n+)FZF_PROJECTS_CMD}})
        "${custom_cmd[@]}"
        return
    fi

    local -a ignore_args=(${(Q)${(Z+n+)FZF_PROJECTS_FD_IGNORE_FILTER}})
    fd --hidden --case-sensitive --base-directory "${FZF_PROJECTS_ROOT_DIRECTORY}" "${ignore_args[@]}" --relative-path --prune "${FZF_PROJECTS_SEARCH_PATTERN}"
}

function _fzf_projects_save_history {
    local entry="$1"
    mkdir -p -- "$(dirname -- "${FZF_PROJECTS_HISTORY_FILE}")"
    {
        printf "%s\n" "${entry}"
        [[ -f "${FZF_PROJECTS_HISTORY_FILE}" ]] && cat -- "${FZF_PROJECTS_HISTORY_FILE}"
    } | awk '!x[$0]++' | head -n "${FZF_PROJECTS_HISTORY_COUNT}" > "${FZF_PROJECTS_HISTORY_FILE}.tmp" \
        && mv -- "${FZF_PROJECTS_HISTORY_FILE}.tmp" "${FZF_PROJECTS_HISTORY_FILE}"
}

function _fzf_projects {
    local line
    line=$(
        {
            [[ -f "${FZF_PROJECTS_HISTORY_FILE}" ]] && head -n "${FZF_PROJECTS_HISTORY_COUNT}" "${FZF_PROJECTS_HISTORY_FILE}"
            _fzf_projects_find_git_dirs | sort -u | xargs -r -d '\n' dirname --
        } | \
        awk '!x[$0]++' | \
        fzf \
        --ansi \
        --height="${FZF_PROJECTS_HEIGHT}" \
        --prompt "${FZF_PROJECTS_PROMPT}" \
        --preview="eza --tree --icons --level=1 --color=always --group-directories-first ${(q)FZF_PROJECTS_ROOT_DIRECTORY}/{}" \
        --preview-window="$(_fzf_projects_preview_window)"
    )

    if [[ -n "$line" && -d "$FZF_PROJECTS_ROOT_DIRECTORY/$line" ]]; then
        _fzf_projects_save_history "$line"
        if [[ "${1:-}" == "--print" ]]; then
            printf "%s\n" "$line"
        else
            builtin cd -- "$FZF_PROJECTS_ROOT_DIRECTORY/$line"
        fi
    fi

    if zle; then zle _fzf_projects_redraw_prompt; fi
}
zle -N _fzf_projects
