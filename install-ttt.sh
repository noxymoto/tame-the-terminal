#!/usr/bin/env bash
# ============================================================================
#  tame-the-terminal — install.sh
#  https://github.com/you/tame-the-terminal
#
#  curl -fsSL https://raw.githubusercontent.com/you/tame-the-terminal/main/install.sh | bash
# ============================================================================

set -e

TTT_DIR="$HOME/.ttt"
BASHRC_D="$HOME/.bashrc.d"
TOOLKIT="$BASHRC_D/ttt.sh"
COMPLETIONS="$BASHRC_D/ttt-completions.sh"
TOOLBX_DIR="$HOME/.toolbx"
BLUEPRINT_DIR="$TOOLBX_DIR/blueprints"
NOTES_DIR="$TOOLBX_DIR/notes"
CONFIG_DIR="$TOOLBX_DIR/config"

# ── Colors ───────────────────────────────────────────────────────────────────
RED='\e[31m'
GREEN='\e[32m'
YELLOW='\e[33m'
CYAN='\e[36m'
DIM='\e[90m'
RESET='\e[0m'

ok()   { echo -e "${GREEN}✓${RESET} $*"; }
info() { echo -e "${CYAN}→${RESET} $*"; }
warn() { echo -e "${YELLOW}⚠${RESET}  $*"; }
err()  { echo -e "${RED}✗${RESET} $*"; }

# ── Banner ───────────────────────────────────────────────────────────────────
echo -e ""
echo -e "${CYAN}  tame-the-terminal${RESET}"
echo -e "${DIM}  the terminal — without the hostility${RESET}"
echo -e "${DIM}  ─────────────────────────────────────${RESET}"
echo ""

# ── Detect package manager ───────────────────────────────────────────────────
detect_pm() {
    if command -v dnf &>/dev/null;    then echo "dnf";    return; fi
    if command -v apt &>/dev/null;    then echo "apt";    return; fi
    if command -v pacman &>/dev/null; then echo "pacman"; return; fi
    if command -v brew &>/dev/null;   then echo "brew";   return; fi
    echo "unknown"
}

install_pkg() {
    local pkg="$1"
    local pm
    pm=$(detect_pm)
    info "Installing $pkg via $pm..."
    case "$pm" in
        dnf)    sudo dnf install -y "$pkg" ;;
        apt)    sudo apt install -y "$pkg" ;;
        pacman) sudo pacman -S --noconfirm "$pkg" ;;
        brew)   brew install "$pkg" ;;
        *)
            warn "Could not detect package manager. Please install '$pkg' manually."
            return 1
            ;;
    esac
}

# ── Check dependencies ───────────────────────────────────────────────────────
info "Checking dependencies..."

if ! command -v fzf &>/dev/null; then
    warn "fzf not found — installing..."
    install_pkg fzf
else
    ok "fzf"
fi

if ! command -v zoxide &>/dev/null; then
    warn "zoxide not found — installing..."
    install_pkg zoxide
else
    ok "zoxide"
fi

# ble.sh — optional, skip if not present, just warn
if [ ! -f "$HOME/.local/share/blesh/ble.sh" ]; then
    warn "ble.sh not found. TTT works without it but autosuggestions won't be available."
    warn "Install it from: https://github.com/akinomyoga/ble.sh"
else
    ok "ble.sh"
fi

echo ""

# ── Create directory structure ───────────────────────────────────────────────
info "Creating ~/.toolbx structure..."
mkdir -p "$BASHRC_D"
mkdir -p "$TOOLBX_DIR"
mkdir -p "$BLUEPRINT_DIR"
mkdir -p "$NOTES_DIR"
mkdir -p "$CONFIG_DIR"
mkdir -p "$TTT_DIR"
ok "Directory structure ready"

# ── Write the toolkit ────────────────────────────────────────────────────────
info "Writing toolkit to $TOOLKIT..."

cat > "$TOOLKIT" << 'TOOLKIT_EOF'
# ============================================================================
#  tame-the-terminal — ttt.sh
#  Sourced automatically from ~/.bashrc.d/
# ============================================================================

# ── Environment detection ────────────────────────────────────────────────────
TTT_INDEX_FILE="/tmp/.nls_index_$$"
export NLS_INDEX_FILE="$TTT_INDEX_FILE"
trap 'rm -f "$NLS_INDEX_FILE"' EXIT

BLUEPRINT_DIR="$HOME/.toolbx/blueprints"
TOOLBX_CONFIG_DIR="$HOME/.toolbx/config"

if [ -f /run/.containerenv ]; then
    is_container=true
    tbx_name=$(grep -oP '(?<=name=")[^"]+' /run/.containerenv 2>/dev/null)
else
    is_container=false
    tbx_name=""
fi

os_tag=""
if [ -f /etc/os-release ]; then
    if   grep -qi 'ubuntu' /etc/os-release; then os_tag="ubuntu"
    elif grep -qi 'fedora' /etc/os-release; then os_tag="fedora"
    elif grep -qi 'arch'   /etc/os-release; then os_tag="arch"
    fi
fi

# ── Editor config ────────────────────────────────────────────────────────────
_get_editor_config() {
    if [ "$is_container" = true ]; then
        echo "$TOOLBX_CONFIG_DIR/editor.${tbx_name}.conf"
    else
        echo "$TOOLBX_CONFIG_DIR/editor.host.conf"
    fi
}

_get_editor() {
    local config
    config=$(_get_editor_config)
    if [ -f "$config" ]; then cat "$config"
    else echo "${EDITOR:-nano}"
    fi
}

# ── nls — numbered ls ────────────────────────────────────────────────────────
nls() {
    local index_file="${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}"
    > "$index_file"
    local items=()

    while IFS= read -r item; do
        realpath "$item" >> "$index_file"
        items+=("$item")
    done < <(command ls "$@")

    local cols=4
    local col_width=20
    local max_len=18
    local col=0
    local idx=1

    for item in "${items[@]}"; do
        local filename
        filename=$(basename "$item")
        local display="$filename"
        if [ "${#filename}" -gt "$max_len" ]; then
            display="${filename:0:$max_len}.."
        fi
        if [ -d "$item" ]; then
            printf "\e[36m%-3s\e[0m \e[34m%-${col_width}s\e[0m" "$idx)" "$display"
        else
            printf "\e[36m%-3s\e[0m %-${col_width}s" "$idx)" "$display"
        fi
        ((col++))
        ((idx++))
        [ $((col % cols)) -eq 0 ] && echo
    done
    [ $((col % cols)) -ne 0 ] && echo
}

# ── nameof — print full path of index item ───────────────────────────────────
nameof() {
    local index_file="${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}"
    local num="${1#\#}"

    if [[ ! "$num" =~ ^[0-9]+$ ]]; then
        echo -e "\e[31mUsage:\e[0m nameof <index>"
        return 1
    fi

    local result
    result=$(sed -n "${num}p" "$index_file")

    if [ -z "$result" ]; then
        echo -e "\e[31mNo item $num in current list.\e[0m"
        return 1
    fi

    echo "$result"
}

# ── wherewasi — recently modified files, numbered ────────────────────────────
wherewasi() {
    local index_file="${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}"
    > "$index_file"
    local count="${1:-10}"
    local items=()

    while IFS= read -r item; do
        realpath "$item" >> "$index_file"
        items+=("$item")
    done < <(find "$PWD" -maxdepth 3 \( -type f -o -type d \) \
        -not -path '*/\.*' \
        -not -path '*/node_modules/*' \
        2>/dev/null | xargs ls -dt 2>/dev/null | head -n "$count")

    local cols=4
    local col_width=20
    local max_len=18
    local col=0
    local idx=1

    for item in "${items[@]}"; do
        local filename
        filename=$(basename "$item")
        local display="$filename"
        if [ "${#filename}" -gt "$max_len" ]; then
            display="${filename:0:$max_len}.."
        fi
        if [ -d "$item" ]; then
            printf "\e[36m%-3s\e[0m \e[34m%-${col_width}s\e[0m" "$idx)" "$display"
        else
            printf "\e[36m%-3s\e[0m %-${col_width}s" "$idx)" "$display"
        fi
        ((col++))
        ((idx++))
        [ $((col % cols)) -eq 0 ] && echo
    done
    [ $((col % cols)) -ne 0 ] && echo
}

# ── goto — universal navigator ───────────────────────────────────────────────
goto() {
    local index_file="${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}"
    local input="$1"

    if [ ! -d "." ]; then cd "$HOME" || return; fi

    # 1. Numeric index
    local num_check="${input#\#}"
    if [[ "$num_check" =~ ^[0-9]+$ ]]; then
        if [ -f "$index_file" ]; then
            local selected
            selected=$(sed -n "${num_check}p" "$index_file")
            if [ -n "$selected" ]; then
                if   [ -d "$selected" ]; then cd "$selected" || return; return 0
                elif [ -f "$selected" ]; then open "$selected";          return 0
                fi
            fi
        fi
    fi

    # 2. Blueprint
    local blueprint_file="$BLUEPRINT_DIR/$input.txt"
    if [ -f "$blueprint_file" ]; then
        echo -e "\e[34mOpening Template:\e[0m $input"
        $(_get_editor) "$blueprint_file"
        return 0
    fi

    # 3. Literal path
    if [ -e "$input" ]; then
        if   [ -d "$input" ]; then cd "$input" || return
        elif [ -f "$input" ]; then open "$input"
        fi
        return 0
    fi

    # 4. Substring search — file vs dir by convention
    local type_flag
    if [[ "$input" == *.* ]]; then type_flag="-type f"
    else                           type_flag="-type d"
    fi

    local results
    results=$(find "$HOME" -maxdepth 5 $type_flag \
        -not -path '*/\.*' \
        -not -path '*/node_modules/*' \
        -iname "*${input}*" \
        2>/dev/null)

    local count
    count=$(echo "$results" | grep -c . 2>/dev/null || echo 0)

    if [ -z "$results" ]; then
        # 5. fzf fallback
        local selected
        selected=$(find "$HOME" -maxdepth 5 $type_flag \
            -not -path '*/\.*' \
            -not -path '*/node_modules/*' \
            2>/dev/null | fzf -q "$input" --select-1 --exit-0)
        if [ -z "$selected" ]; then
            echo -e "\e[31mNo match for '$input'.\e[0m"
            return 1
        fi
        if   [ -d "$selected" ]; then cd "$selected" || return
        elif [ -f "$selected" ]; then open "$selected"
        fi

    elif [ "$count" -eq 1 ]; then
        if   [ -d "$results" ]; then cd "$results" || return
        elif [ -f "$results" ]; then open "$results"
        fi

    else
        echo -e "\e[33mMultiple matches found:\e[0m"
        local i=1
        local matches=()
        while IFS= read -r item; do
            echo -e " \e[36m$i)\e[0m $item"
            matches+=("$item")
            ((i++))
        done <<< "$results"

        read -p "Choose [1-$((i-1))]: " choice
        if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -lt "$i" ]; then
            local sel="${matches[$((choice-1))]}"
            if   [ -d "$sel" ]; then cd "$sel" || return
            elif [ -f "$sel" ]; then open "$sel"
            fi
        else
            echo -e "\e[90mCancelled.\e[0m"
        fi
    fi
}

# ── open — smart file opener ─────────────────────────────────────────────────
open() {
    if [ -z "$1" ]; then
        echo -e "\e[31mUsage: open <file or #n>\e[0m"
        return 1
    fi

    local target="$1"

    if [[ "$target" =~ ^#?[0-9]+$ ]]; then
        local num="${target#\#}"
        target=$(sed -n "${num}p" "${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}")
        if [ -z "$target" ]; then
            echo -e "\e[31mNo item $num in list.\e[0m"
            return 1
        fi
    fi

    if [ ! -e "$target" ]; then
        echo -e "\e[31mFile not found: $target\e[0m"
        return 1
    fi

    local ext="${target##*.}"
    if [[ "$target" == *.* && "$ext" != "o" ]]; then
        $(_get_editor) "$target"
    else
        local opener
        if [ -f /run/.containerenv ]; then
            opener="flatpak-spawn --host xdg-open"
        elif command -v xdg-open &>/dev/null; then
            opener="xdg-open"
        else
            echo -e "\e[31mNo opener found.\e[0m"; return 1
        fi
        $opener "$target" 2>/dev/null & disown
    fi

    echo -e "\e[32mOpening:\e[0m $target"
}

# ── rename — rename anything, anywhere ──────────────────────────────────────
rename() {
    local src_input=""
    local dst_input=""
    local index_file="${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}"

    if [[ "$2" == "to" && -n "$3" ]]; then
        src_input="$1"
        dst_input="$3"
    else
        echo -e "\e[31mUsage:\e[0m rename <file/folder or #index> to <newname>"
        return 1
    fi

    local source=""
    local num_check="${src_input#\#}"

    if [[ "$num_check" =~ ^[0-9]+$ ]]; then
        source=$(sed -n "${num_check}p" "$index_file")
        if [ -z "$source" ] || [ ! -e "$source" ]; then
            echo -e "\e[31mError:\e[0m Index $num_check not found in current list."
            return 1
        fi

    elif [ -e "$src_input" ]; then
        source=$(realpath "$src_input")

    else
        local type_flag
        if [[ "$src_input" == *.* ]]; then type_flag="-type f"
        else                               type_flag="-type d"
        fi

        local results
        results=$(find "$HOME" -maxdepth 5 $type_flag \
            -not -path '*/\.*' \
            -not -path '*/node_modules/*' \
            -iname "*${src_input}*" \
            2>/dev/null)

        local count
        count=$(echo "$results" | grep -c . 2>/dev/null || echo 0)

        if [ -z "$results" ]; then
            source=$(find "$HOME" -maxdepth 5 $type_flag \
                -not -path '*/\.*' \
                -not -path '*/node_modules/*' \
                2>/dev/null | fzf -q "$src_input" --select-1 --exit-0)
            if [ -z "$source" ]; then
                echo -e "\e[31mNo match found for '$src_input'.\e[0m"
                return 1
            fi

        elif [ "$count" -eq 1 ]; then
            source="$results"

        else
            echo -e "\e[33mMultiple matches found:\e[0m"
            local i=1
            local matches=()
            while IFS= read -r item; do
                echo -e " \e[36m$i)\e[0m $item"
                matches+=("$item")
                ((i++))
            done <<< "$results"

            read -p "Rename which? [1-$((i-1))]: " choice
            if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -lt "$i" ]; then
                source="${matches[$((choice-1))]}"
            else
                echo -e "\e[90mCancelled.\e[0m"; return 0
            fi
        fi
    fi

    if [ -z "$source" ] || [ ! -e "$source" ]; then
        echo -e "\e[31mError:\e[0m Could not resolve '$src_input'."
        return 1
    fi

    local parent
    parent=$(dirname "$source")
    local destination="$parent/$dst_input"

    if [ -e "$destination" ]; then
        echo -e "\e[33mWarning:\e[0m '$dst_input' already exists in '$parent'."
        read -p "Overwrite? [y/N]: " confirm
        [[ "$confirm" != [yY] ]] && echo -e "\e[90mCancelled.\e[0m" && return 0
    fi

    \mv "$source" "$destination"
    echo -e "\e[32m✓\e[0m $(basename "$source") \e[90m→\e[0m \e[32m$dst_input\e[0m \e[90m(in $parent)\e[0m"
}

# ── put — move to destination ────────────────────────────────────────────────
put() {
    local src_input="$1"
    local dst_input="$2"
    local source=""
    local destination=""
    local index_file="${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}"

    local num_check="${src_input#\#}"
    if [[ "$num_check" =~ ^[0-9]+$ ]]; then
        source=$(sed -n "${num_check}p" "$index_file")
    elif [ -e "$src_input" ]; then
        source=$(realpath "$src_input")
    else
        local results
        results=$(find "$HOME" -maxdepth 5 \( -type d -o -type f \) \
            -not -path '*/\.*' -not -path '*/node_modules/*' \
            -iname "*${src_input}*" 2>/dev/null)
        local count
        count=$(echo "$results" | grep -c . 2>/dev/null || echo 0)
        if [ -z "$results" ]; then
            echo -e "\e[31mError:\e[0m No match for '$src_input'."; return 1
        elif [ "$count" -eq 1 ]; then
            source="$results"
        else
            echo -e "\e[33mMultiple sources found:\e[0m"
            local i=1; local matches=()
            while IFS= read -r item; do
                echo -e " \e[36m$i)\e[0m $item"; matches+=("$item"); ((i++))
            done <<< "$results"
            read -p "Which? [1-$((i-1))]: " choice
            [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -lt "$i" ] \
                && source="${matches[$((choice-1))]}"
        fi
    fi

    if [[ "$dst_input" == "here" ]]; then
        destination=$(pwd)
    else
        local dst_num="${dst_input#\#}"
        if [[ "$dst_num" =~ ^[0-9]+$ ]]; then
            destination=$(sed -n "${dst_num}p" "$index_file")
        elif [ -d "$dst_input" ]; then
            destination=$(realpath "$dst_input")
        else
            local dst_results
            dst_results=$(find "$HOME" -maxdepth 5 -type d \
                -not -path '*/\.*' -not -path '*/node_modules/*' \
                -iname "*${dst_input}*" 2>/dev/null)
            local dst_count
            dst_count=$(echo "$dst_results" | grep -c . 2>/dev/null || echo 0)
            if [ -z "$dst_results" ]; then
                echo -e "\e[31mError:\e[0m No destination matching '$dst_input'."; return 1
            elif [ "$dst_count" -eq 1 ]; then
                destination="$dst_results"
            else
                echo -e "\e[33mMultiple destinations:\e[0m"
                local i=1; local dmatches=()
                while IFS= read -r item; do
                    echo -e " \e[36m$i)\e[0m $item"; dmatches+=("$item"); ((i++))
                done <<< "$dst_results"
                read -p "Where to? [1-$((i-1))]: " choice
                [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -lt "$i" ] \
                    && destination="${dmatches[$((choice-1))]}"
            fi
        fi
    fi

    if [ -n "$source" ] && [ -n "$destination" ]; then
        if [ "$(dirname "$source")" == "$destination" ]; then
            echo -e "\e[33mNote:\e[0m Already at destination."; return 0
        fi
        \mv -iv "$source" "$destination/"
    fi
}

# ── dup — copy to destination ────────────────────────────────────────────────
dup() {
    local src_input="$1"
    local dst_input="$2"
    local source=""
    local destination=""
    local index_file="${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}"

    local num_check="${src_input#\#}"
    if [[ "$num_check" =~ ^[0-9]+$ ]]; then
        source=$(sed -n "${num_check}p" "$index_file")
    elif [ -e "$src_input" ]; then
        source=$(realpath "$src_input")
    else
        local results
        results=$(find "$HOME" -maxdepth 5 \( -type d -o -type f \) \
            -not -path '*/\.*' -not -path '*/node_modules/*' \
            -iname "*${src_input}*" 2>/dev/null)
        local count
        count=$(echo "$results" | grep -c . 2>/dev/null || echo 0)
        if [ -z "$results" ]; then
            echo -e "\e[31mError:\e[0m No match for '$src_input'."; return 1
        elif [ "$count" -eq 1 ]; then source="$results"
        else
            echo -e "\e[33mMultiple sources:\e[0m"
            local i=1; local matches=()
            while IFS= read -r item; do
                echo -e " \e[36m$i)\e[0m $item"; matches+=("$item"); ((i++))
            done <<< "$results"
            read -p "Which? [1-$((i-1))]: " choice
            [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -lt "$i" ] \
                && source="${matches[$((choice-1))]}"
        fi
    fi

    if [[ "$dst_input" == "here" ]] || [ -z "$dst_input" ]; then
        destination=$(pwd)
    else
        local dst_num="${dst_input#\#}"
        if [[ "$dst_num" =~ ^[0-9]+$ ]]; then
            destination=$(sed -n "${dst_num}p" "$index_file")
        elif [ -d "$dst_input" ]; then
            destination=$(realpath "$dst_input")
        else
            destination=$(find "$HOME" -maxdepth 5 -type d \
                -not -path '*/\.*' -not -path '*/node_modules/*' \
                -iname "*${dst_input}*" 2>/dev/null | head -n 1)
        fi
    fi

    local filename
    filename=$(basename "$source")
    if [ -e "$destination/$filename" ]; then
        echo -e "\e[33mConflict:\e[0m '$filename' exists in '$destination'."
        read -p "Overwrite (o), Rename (r), Cancel (c)? [o/r/c]: " choice
        case "$choice" in
            o) ;;
            r) read -p "New name: " new_name
               \cp -rpv "$source" "$destination/$new_name"; return 0 ;;
            *) echo "Cancelled."; return 0 ;;
        esac
    fi

    if [ -n "$source" ] && [ -n "$destination" ]; then
        echo -e "\e[34mCopying:\e[0m $filename → $destination"
        \cp -rpv "$source" "$destination/"
    fi
}

# ── zap — delete safely ──────────────────────────────────────────────────────
zap() {
    local input="$1"
    local target=""
    local index_file="${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}"

    if [ -z "$input" ]; then
        echo -e "\e[31mUsage:\e[0m zap <file/folder or #index>"; return 1
    fi

    local num_check="${input#\#}"
    if [[ "$num_check" =~ ^[0-9]+$ ]]; then
        [ -f "$index_file" ] && target=$(sed -n "${num_check}p" "$index_file")
    elif [ -e "$input" ]; then
        target=$(realpath "$input")
    else
        local results
        results=$(find "$HOME" -maxdepth 5 \( -type d -o -type f \) \
            -not -path '*/\.*' -not -path '*/node_modules/*' \
            -iname "*${input}*" 2>/dev/null)
        local count
        count=$(echo "$results" | grep -c . 2>/dev/null || echo 0)
        if [ -z "$results" ]; then
            echo -e "\e[31mError:\e[0m No match for '$input'."; return 1
        elif [ "$count" -eq 1 ]; then target="$results"
        else
            echo -e "\e[33mMultiple matches:\e[0m"
            local i=1; local matches=()
            while IFS= read -r item; do
                echo -e " \e[36m$i)\e[0m $item"; matches+=("$item"); ((i++))
            done <<< "$results"
            read -p "Zap which? [1-$((i-1))]: " choice
            [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -lt "$i" ] \
                && target="${matches[$((choice-1))]}"
        fi
    fi

    if [ -z "$target" ] || [ ! -e "$target" ]; then
        echo -e "\e[31mError:\e[0m Target not found."; return 1
    fi

    local type_label="\e[32mfile\e[0m"
    [ -d "$target" ] && type_label="\e[34mdirectory\e[0m"

    echo -e "\e[31m⚠  WARNING:\e[0m About to delete $type_label: \e[4m$target\e[0m"
    read -p "Are you sure? [y/N]: " confirm

    if [[ "$confirm" == [yY] ]]; then
        \rm -rfv "$target"
        echo -e "\e[32m✓ Zapped.\e[0m"
    else
        echo -e "\e[90mCancelled.\e[0m"
    fi
}

# ── start — create dir or file and enter/open it ─────────────────────────────
start() {
    local target="$1"
    if [ -z "$target" ]; then echo "Usage: start <dir|file>"; return 1; fi

    if [[ "$target" == *.* && "$target" != .* ]]; then
        local dir
        dir=$(dirname "$target")
        mkdir -p "$dir"
        cd "$dir" || return
        $(_get_editor) "$target"
    else
        mkdir -p "$target"
        cd "$target" || return
    fi
}

# ── note — directory-scoped notes ────────────────────────────────────────────
note() {
    local note_file="$HOME/.toolbx/notes/$(echo "$PWD" | tr '/' '_').md"
    mkdir -p "$HOME/.toolbx/notes"

    if [ -z "$1" ]; then
        if [ -f "$note_file" ]; then
            echo -e "\e[33m📝 Notes for $PWD:\e[0m"
            echo -e "\e[90m─────────────────────────────\e[0m"
            cat "$note_file"
            echo -e "\e[90m─────────────────────────────\e[0m"
        else
            echo -e "\e[90mNo notes for this directory.\e[0m"
        fi
    else
        echo "$(date '+%Y-%m-%d %H:%M') — $*" >> "$note_file"
        echo -e "\e[32m✓ Note saved.\e[0m"
    fi
}

# ── whereami — current context snapshot ──────────────────────────────────────
whereami() {
    echo -e "OS:        \e[36m${os_tag:-unknown}\e[0m"
    echo -e "Container: \e[35m${tbx_name:-None (Host)}\e[0m"
    echo -e "Path:      \e[32m$PWD\e[0m"

    local branch
    branch=$(git branch --show-current 2>/dev/null)
    [ -n "$branch" ] && echo -e "Branch:    \e[33m$branch\e[0m"

    local dirname="${PWD##*/}"
    [ -f "$BLUEPRINT_DIR/$dirname.txt" ] && echo -e "Blueprint: \e[34m$dirname\e[0m"

    local note_file="$HOME/.toolbx/notes/$(echo "$PWD" | tr '/' '_').md"
    [ -f "$note_file" ] && echo -e "Note:      \e[90m$(tail -1 "$note_file")\e[0m"
}

# ── trace — keyword search across history, dirs, toolboxes ───────────────────
trace() {
    local query="$1"
    if [ -z "$query" ]; then
        echo -e "\e[31mUsage: trace {keyword}\e[0m"; return 1
    fi

    echo -e "\e[34m┏━ Tracing: \e[36m$query\e[0m ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓"

    history -r
    local hist_matches
    hist_matches=$(history | grep -i "$query" | grep -v "trace $query" | tail -n 5)
    echo -e "┃ \e[33mRecent Commands:\e[0m"
    if [ -n "$hist_matches" ]; then echo "$hist_matches" | sed 's/^/┃  /'
    else echo -e "┃  \e[90mNone.\e[0m"; fi

    echo -e "┃"
    echo -e "┃ \e[33mRelated Directories:\e[0m"
    local dir_matches
    dir_matches=$(find "$HOME" -maxdepth 3 -type d -iname "*$query*" 2>/dev/null | head -n 3)
    if [ -n "$dir_matches" ]; then echo "$dir_matches" | sed 's/^/┃  /'
    else echo -e "┃  \e[90mNone.\e[0m"; fi

    echo -e "┃"
    echo -e "┃ \e[33mToolbox Context:\e[0m"
    if [ "$is_container" = true ]; then
        echo -e "┃  \e[32m(Inside: $tbx_name)\e[0m"
    else
        echo -e "┃  \e[90m(Host)\e[0m"
    fi
    local tbx_matches
    tbx_matches=$(toolbox list 2>/dev/null | grep -i "$query")
    if [ -n "$tbx_matches" ]; then echo "$tbx_matches" | sed 's/^/┃  /'
    else echo -e "┃  \e[90mNo matching toolboxes.\e[0m"; fi

    echo -e "\e[34m┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛\e[0m"

    if [ -n "$dir_matches" ]; then
        local top_dir
        top_dir=$(echo "$dir_matches" | head -n 1)
        if [ "$PWD" != "$top_dir" ]; then
            echo -e "\n\e[33mMatch:\e[0m $top_dir"
            read -p "Jump there? [y/N]: " ans
            [[ "$ans" == "y" ]] && cd "$top_dir"
        fi
    fi
}

# ── Blueprint tools ──────────────────────────────────────────────────────────
mkbp() {
    local name="$1"
    if [ -z "$name" ]; then echo -e "\e[31mUsage: mkbp <name>\e[0m"; return 1; fi

    local file="$BLUEPRINT_DIR/$name.txt"
    if [ ! -f "$file" ]; then
        echo -e "# Blueprint: $name" >> "$file"
        echo -e "src/\n  main.txt\n  utils/\ndocs/\nREADME.md" >> "$file"
    fi
    $(_get_editor) "$file"
}

list-blueprints() {
    echo -e "\e[33m📜 Blueprints:\e[0m"
    local blueprints=()
    while IFS= read -r f; do
        blueprints+=("$f")
    done < <(\ls -1 "$BLUEPRINT_DIR" 2>/dev/null | sed 's/\.txt$//')

    if [ ${#blueprints[@]} -eq 0 ]; then
        echo "  (None. Use mkbp to create one.)"; return
    fi

    echo -e "\e[90m────────────────────────────────\e[0m"
    local i=1
    for bp in "${blueprints[@]}"; do
        echo -e "  \e[36m$i)\e[0m $bp"; ((i++))
    done
    echo -e "\e[90m────────────────────────────────\e[0m"

    read -p "Edit a blueprint? [Number or N]: " choice
    if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -lt "$i" ]; then
        mkbp "${blueprints[$((choice-1))]}"
    fi
}

cre8() {
    local blueprint_name=""
    local project_root=""
    local last_file=""
    local in_block=false
    local indent_unit=0

    while [[ "$#" -gt 0 ]]; do
        case "$1" in
            --name) project_root="$2"; shift 2 ;;
            *) blueprint_name="$1"; shift 1 ;;
        esac
    done

    [ -z "$project_root" ] && project_root="$blueprint_name"
    local manifest="$BLUEPRINT_DIR/$blueprint_name.txt"

    if [ -z "$blueprint_name" ] || [ ! -f "$manifest" ]; then
        echo -e "\e[31mError: Blueprint '$blueprint_name' not found.\e[0m"; return 1
    fi

    if [ -d "$project_root" ]; then
        echo -e "\e[33m⚠  '$project_root' already exists. Overwrite? [y/N]:\e[0m "
        read -r answer
        [[ "$answer" != [yY] ]] && echo -e "\e[90mCancelled.\e[0m" && return 0
    fi

    echo -e "\e[34mCreating \e[36m$blueprint_name\e[34m instance: \e[36m$project_root\e[34m in $(pwd)\e[0m"
    mkdir -p "$project_root"
    pushd "$project_root" > /dev/null

    declare -A paths

    while IFS= read -r line || [ -n "$line" ]; do
        local trimmed="${line#"${line%%[! ]*}"}"
        trimmed="${trimmed%"${trimmed##*[! ]}"}"
        [[ -z "$trimmed" || "$trimmed" =~ ^# ]] && continue

        if [[ "$trimmed" == "{{{" ]]; then in_block=true; continue
        elif [[ "$trimmed" == "}}}" ]]; then in_block=false; continue; fi

        if [ "$in_block" = true ]; then
            [ -n "$last_file" ] && echo "$line" >> "$last_file"; continue
        fi

        local leading=0 tmp="$line"
        while [[ "${tmp:0:1}" == " " ]]; do ((leading++)); tmp="${tmp:1}"; done
        local tab_leading=0; tmp="$line"
        while [[ "${tmp:0:1}" == $'\t' ]]; do ((tab_leading++)); tmp="${tmp:1}"; done

        local depth=0
        if (( tab_leading > 0 )); then depth=$tab_leading
        elif (( leading > 0 )); then
            (( indent_unit == 0 )) && indent_unit=$leading
            depth=$(( leading / indent_unit ))
        fi

        local content="${trimmed%/}"
        for key in "${!paths[@]}"; do (( key > depth + 1 )) && unset paths[$key]; done
        paths[$((depth + 1))]="$content"

        local full_path=""
        for (( i=1; i<=depth+1; i++ )); do
            full_path="${full_path:+$full_path/}${paths[$i]}"
        done

        if [[ "$content" =~ ^\*.*\*$ ]]; then
            local raw_path="${content//\*/}"
            local source_path
            source_path=$(eval echo "$raw_path")
            if [ -e "$source_path" ]; then
                local link_name
                link_name=$(basename "$source_path")
                [ ! -e "./$link_name" ] && ln -s "$source_path" "./$link_name"
                echo -e "  \e[35msym\e[0m  $link_name"
            fi
            last_file=""; continue
        fi

        if [[ "$trimmed" == */ ]]; then
            mkdir -p "$full_path"; last_file=""
            echo -e "  \e[34mdir\e[0m  $full_path"
        else
            mkdir -p "$(dirname "$full_path")" 2>/dev/null
            touch "$full_path"; last_file="$full_path"
            echo -e "  \e[32mfile\e[0m $full_path"
        fi
    done < "$manifest"

    popd > /dev/null
    echo -e "\e[32mDone. Enter with:\e[0m goto $project_root"
}

# ── foolbox — isolated toolbox ───────────────────────────────────────────────
foolbox() {
    local name="" distro="" network="none"
    while [[ "$#" -gt 0 ]]; do
        case "$1" in
            -distro)  distro="$2";  shift 2 ;;
            -network) network="$2"; shift 2 ;;
            *) name="$1"; shift ;;
        esac
    done

    if [ -z "$name" ]; then
        echo -e "\e[31mUsage: foolbox <name> [-distro <distro>] [-network <mode>]\e[0m"
        return 1
    fi

    local args="--name $name"
    [ -n "$distro" ] && args="$args --image $distro"

    echo -e "\e[34mCreating isolated container: $name\e[0m"
    toolbox create $args
    podman network disconnect podman "$name" 2>/dev/null
    [ "$network" != "none" ] && podman network connect "$network" "$name" 2>/dev/null

    toolbox run --container "$name" bash -c "mkdir -p ~/.toolbx"
    toolbox run --container "$name" bash -c "cat > ~/.bashrc" < ~/.bashrc
    tar -C ~ -cf - .toolbx 2>/dev/null | toolbox run --container "$name" bash -c "tar -C ~ -xf -"

    echo -e "\e[32m✓ Foolbox '$name' ready.\e[0m Enter with: toolbox enter $name"
    echo -e "\e[33m⚠  Network: $network\e[0m"
}

# ── gotoconfig — set per-environment editor ───────────────────────────────────
gotoconfig() {
    local config current env_name
    config=$(_get_editor_config)
    current=$(_get_editor)
    env_name="${tbx_name:-host}"

    echo -e "\e[34m┏━ ttt config ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓\e[0m"
    echo -e "\e[34m┃\e[0m Environment: \e[36m$env_name\e[0m"
    echo -e "\e[34m┃\e[0m Editor:      \e[32m$current\e[0m"
    echo -e "\e[34m┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\e[0m"
    echo ""

    local i=1; local editors=()
    for ed in micro nano vim nvim emacs code gedit kate; do
        if command -v "$ed" &>/dev/null; then
            if [ "$ed" = "$current" ]; then
                echo -e "  \e[36m$i)\e[0m \e[32m$ed ✓\e[0m"
            else
                echo -e "  \e[36m$i)\e[0m $ed"
            fi
            editors+=("$ed"); ((i++))
        fi
    done
    echo -e "  \e[36m$i)\e[0m custom..."

    read -p "Choose [1-$i]: " choice
    if [[ "$choice" =~ ^[0-9]+$ ]]; then
        if [ "$choice" -eq "$i" ]; then
            read -p "Editor command: " custom_ed
            if command -v "$custom_ed" &>/dev/null; then
                echo "$custom_ed" > "$config"
                echo -e "\e[32m✓ Set to '$custom_ed' for $env_name\e[0m"
            else
                echo -e "\e[31mNot found.\e[0m"; return 1
            fi
        elif [ "$choice" -lt "$i" ]; then
            local sel="${editors[$((choice-1))]}"
            echo "$sel" > "$config"
            echo -e "\e[32m✓ Set to '$sel' for $env_name\e[0m"
        fi
    fi
}

# ── run — natural language chaining ──────────────────────────────────────────
run() {
    local cmd=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            and|then)
                [[ ${#cmd[@]} -gt 0 ]] && { "${cmd[@]}" || return 1; cmd=(); } ;;
            *) cmd+=("$1") ;;
        esac
        shift
    done
    [[ ${#cmd[@]} -gt 0 ]] && "${cmd[@]}"
}

# ── zoxide ───────────────────────────────────────────────────────────────────
if command -v zoxide &>/dev/null; then
    eval "$(zoxide init bash)"
fi

# ── Aliases ───────────────────────────────────────────────────────────────────
alias ls="nls"
alias z="goto"
alias c="clear"
alias ..="cd .."

TOOLKIT_EOF

ok "Toolkit written"

# ── Write completions ────────────────────────────────────────────────────────
info "Writing completions to $COMPLETIONS..."

cat > "$COMPLETIONS" << 'COMP_EOF'
# ============================================================================
#  tame-the-terminal — completions
# ============================================================================

# Shared index completion helper
_ttt_index_completions() {
    local index_file="${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}"
    [ -f "$index_file" ] || return
    local i=1
    local names=()
    while IFS= read -r path; do
        names+=("$i:$(basename "$path")")
        ((i++))
    done < "$index_file"
    printf '%s\n' "${names[@]}"
}

_ttt_blueprint_completions() {
    \ls -1 "$HOME/.toolbx/blueprints" 2>/dev/null | sed 's/\.txt$//'
}

# goto — complete from index basenames + blueprint names
_goto_complete() {
    local cur="${COMP_WORDS[COMP_CWORD]}"
    local candidates
    candidates=$(
        _ttt_index_completions | awk -F: '{print $2}'
        _ttt_blueprint_completions
    )
    mapfile -t COMPREPLY < <(compgen -W "$candidates" -- "$cur")
}
complete -F _goto_complete goto
complete -F _goto_complete z

# nameof — complete from index numbers
_nameof_complete() {
    local cur="${COMP_WORDS[COMP_CWORD]}"
    local index_file="${NLS_INDEX_FILE:-$HOME/.toolbx/.nls_index}"
    [ -f "$index_file" ] || return
    local count
    count=$(wc -l < "$index_file")
    local nums
    nums=$(seq 1 "$count" 2>/dev/null)
    mapfile -t COMPREPLY < <(compgen -W "$nums" -- "$cur")
}
complete -F _nameof_complete nameof

# cre8 — complete from blueprint names
_cre8_complete() {
    local cur="${COMP_WORDS[COMP_CWORD]}"
    mapfile -t COMPREPLY < <(compgen -W "$(_ttt_blueprint_completions)" -- "$cur")
}
complete -F _cre8_complete cre8
complete -F _cre8_complete mkbp

# set-theme — complete theme names
_theme_complete() {
    local cur="${COMP_WORDS[COMP_CWORD]}"
    local themes="default verbose v1 stryker cake"
    mapfile -t COMPREPLY < <(compgen -W "$themes" -- "$cur")
}
complete -F _theme_complete set-theme

# rename — complete "to" keyword after first arg
_rename_complete() {
    local cur="${COMP_WORDS[COMP_CWORD]}"
    local prev="${COMP_WORDS[COMP_CWORD-1]}"
    if [ "${#COMP_WORDS[@]}" -eq 2 ]; then
        local candidates
        candidates=$(_ttt_index_completions | awk -F: '{print $2}')
        mapfile -t COMPREPLY < <(compgen -W "$candidates" -- "$cur")
    elif [ "${#COMP_WORDS[@]}" -eq 3 ]; then
        COMPREPLY=("to")
    fi
}
complete -F _rename_complete rename

COMP_EOF

ok "Completions written"

# ── Hook into .bashrc ────────────────────────────────────────────────────────
info "Checking ~/.bashrc for .bashrc.d sourcing..."

BASHRC_HOOK='if [ -d ~/.bashrc.d ]; then for rc in ~/.bashrc.d/*; do [ -f "$rc" ] && . "$rc"; done; fi'

if ! grep -q '.bashrc.d' "$HOME/.bashrc" 2>/dev/null; then
    echo "" >> "$HOME/.bashrc"
    echo "# tame-the-terminal" >> "$HOME/.bashrc"
    echo "$BASHRC_HOOK" >> "$HOME/.bashrc"
    ok "Hooked into ~/.bashrc"
else
    ok "~/.bashrc already sources ~/.bashrc.d"
fi

# ── Write a sample blueprint ─────────────────────────────────────────────────
if [ ! -f "$BLUEPRINT_DIR/project.txt" ]; then
    cat > "$BLUEPRINT_DIR/project.txt" << 'BP_EOF'
# Blueprint: project
src/
  main.txt
docs/
README.md
BP_EOF
    ok "Sample blueprint written (project)"
fi

# ── Done ─────────────────────────────────────────────────────────────────────
echo ""
echo -e "${DIM}  ─────────────────────────────────────${RESET}"
echo -e "${GREEN}  tame-the-terminal installed.${RESET}"
echo ""
echo -e "  Open a new terminal or run:"
echo -e "  ${CYAN}source ~/.bashrc${RESET}"
echo ""
echo -e "  ${DIM}Commands: goto  nls  wherewasi  whereami  rename${RESET}"
echo -e "  ${DIM}          put   dup  zap        note      trace${RESET}"
echo -e "  ${DIM}          cre8  mkbp nameof     run       foolbox${RESET}"
echo ""
