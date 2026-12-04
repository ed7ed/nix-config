#!/usr/bin/env zsh

# Copyright (c) 2026 Illia Danko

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

: ${FZF_NOTES_DIRECTORY:="$HOME/.fzf_notes"}
: ${FZF_NOTES_PREVIEW_LINES_COUNT:="14"}
: ${FZF_NOTES_PREVIEWER:="fzf-notes-previewer"}
: ${FZF_NOTES_PREVIEW_WINDOW:="nohidden|hidden,down"}
: ${FZF_NOTES_PREVIEW_COLUMNS_THRESHOLD:="160"}
: ${FZF_NOTES_PROMPT:='Notes> '}
: ${FZF_NOTES_COPY_COMMAND:="${CLIPBOARD_COPY_COMMAND:-wl-copy}"}
: ${FZF_NOTES_CMD:="rg --no-column --line-number --no-heading --color=always --colors='match:none' --smart-case -- '\S'"}

# Ensure precmds are run after cd.
function _fzf_notes_redraw_prompt {
    local precmd
    for precmd in $precmd_functions; do
        $precmd
    done
    zle reset-prompt
}
zle -N _fzf_notes_redraw_prompt

function _fzf_notes_preview {
    local states=("${(s[|])FZF_NOTES_PREVIEW_WINDOW}")
    if (( ${#states[@]} != 2 )); then
        echo "${FZF_NOTES_PREVIEW_WINDOW}"
        return
    fi
    local cols="${COLUMNS:-$(tput cols 2>/dev/null || echo 80)}"
    (( cols < FZF_NOTES_PREVIEW_COLUMNS_THRESHOLD )) && echo "${states[2]}" || echo "${states[1]}"
}

function _fzf_notes_new_entry {
    [ -n "${1:-}" ] || return 0
    local target="${FZF_NOTES_DIRECTORY}/$1"
    mkdir -p -- "$(dirname -- "${target}")"
    ${=EDITOR:-nvim} -- "${target}"
}

function _fzf_notes_jump {
    [ -n "${1:-}" ] || return 0
    local file line_num
    IFS=: read -r file line_num _ <<< "$1"
    [[ -n "${file}" && -n "${line_num}" ]] || return 0
    ${=EDITOR:-nvim} "+${line_num}" -- "${FZF_NOTES_DIRECTORY}/${file}"
}

function _fzf_notes {
    local copy_key="${FZF_NOTES_COPY_KEY:-alt-w}"
    local new_note_key="${FZF_NOTES_NEW_NOTE_KEY:-ctrl-o}"
    local -a notes_cmd=(${(Q)${(Z+n+)FZF_NOTES_CMD}})
    local lines

    lines=$(
        "${notes_cmd[@]}" "${FZF_NOTES_DIRECTORY}" | \
        "${FZF_NOTES_PREVIEWER}" -ns "${FZF_NOTES_DIRECTORY}" | \
        fzf \
        --ansi \
        --bind "${copy_key}:execute-silent(echo -n {3..} | ${FZF_NOTES_COPY_COMMAND})" \
        --delimiter=":" \
        --expect="${new_note_key}" \
        --header="${copy_key}:copy, ${new_note_key}:new" \
        --height='40%' \
        --multi \
        --preview-window="$(_fzf_notes_preview)" \
        --preview="${(q)FZF_NOTES_PREVIEWER} -np ${(q)FZF_NOTES_DIRECTORY} {1} {2} ${FZF_NOTES_PREVIEW_LINES_COUNT}" \
        --print-query \
        --prompt "${FZF_NOTES_PROMPT}" \
        --query="$*"
    )
    if [[ -z "$lines" ]]; then
        if zle; then zle _fzf_notes_redraw_prompt; fi
        return 1
    fi

    local -a out=("${(@f)lines}")
    if [[ "${out[2]:-}" == "$new_note_key" ]]; then
        _fzf_notes_new_entry "${out[1]:-}"
    else
        _fzf_notes_jump "${out[-1]:-}"
    fi
    if zle; then zle _fzf_notes_redraw_prompt; fi
}

zle -N _fzf_notes
