#!/usr/bin/env bash

set -euo pipefail

_HELP="""
Script for moving a tmux window to the session shown by the tmux client running in Alacritty.
Usage:
${BASH_SOURCE[0]} [options]

Required options
    -w|--window [id]        Window to move (tmux target, e.g. @12)

Optional (actions, mutually exclusive):
    --get-session           Print the Alacritty client's session and exit

Optional:
    -v|--verbose            Enable verbosity (set -x)
    -h|--help               Display this message and exit
"""

# default values
_TERMINAL_PATTERN="${TERMINAL_PATTERN:-alacritty}"
_REQUIRED_COMMANDS=(tmux ps)
_ACTION=""
_WINDOW=""
_VERBOSE=false

function help {
    echo "$_HELP"
}

function log {
    echo >&2 "$@"
}

function notify {
    log "$*"
    [ -n "${TMUX:-}" ] && tmux display-message "$*"
    return 0
}

function die {
    notify "Error: $*"
    exit 1
}

function usage_error {
    log "Error: $*"
    help >&2
    exit 2
}

function require_cmd {
    local cmd
    for cmd in "$@"; do
        command -v "$cmd" &>/dev/null || die "Required command not found: $cmd"
    done
}

function _set_action {
    [ -n "$_ACTION" ] && usage_error "Options --${_ACTION} and --$1 are mutually exclusive."
    _ACTION="$1"
}

function get_parameters {
    while [ $# -gt 0 ]; do
        case $1 in
        --get-session) _set_action "get-session" ;;
        -v | --verbose) _VERBOSE=true ;;
        -w | --window)
            [ $# -lt 2 ] && usage_error "$1 requires a value."
            shift
            _WINDOW="$1"
            ;;
        -h | --help)
            help
            exit 0
            ;;
        *) usage_error "Unknown parameter: $1" ;;
        esac
        shift
    done

    [ -z "$_ACTION" ] && [ -z "$_WINDOW" ] && usage_error "Please specify --window."
    return 0
}

# Returns 0 if any ancestor of the given pid is the terminal app.
function _is_in_terminal {
    local pid="$1"
    local ppid comm
    while [ -n "$pid" ] && [ "$pid" -gt 1 ]; do
        read -r ppid comm < <(ps -o ppid= -o comm= -p "$pid") || return 1
        [[ "$(echo "$comm" | tr '[:upper:]' '[:lower:]')" == *"$_TERMINAL_PATTERN"* ]] && return 0
        pid="$ppid"
    done
    return 1
}

# Prints the session of the most recently active client running in the terminal app.
function get_session {
    local pid activity session
    local best_activity=-1 best_session=""
    while read -r pid activity session; do
        _is_in_terminal "$pid" || continue
        if [ "$activity" -gt "$best_activity" ]; then
            best_activity="$activity"
            best_session="$session"
        fi
    done < <(tmux list-clients -F '#{client_pid} #{client_activity} #{session_name}')

    [ -z "$best_session" ] && return 1
    echo "$best_session"
}

function move_window {
    local target current
    target="$(get_session)" || {
        notify "No ${_TERMINAL_PATTERN} tmux client found"
        return 0
    }
    current="$(tmux display-message -p -t "$_WINDOW" '#{session_name}')"

    if [ "$current" = "$target" ]; then
        notify "Window is already in session ${target}"
        return 0
    fi

    tmux move-window -s "$_WINDOW" -t "${target}:"
    tmux select-window -t "$_WINDOW"
    notify "Moved window to session ${target}"
}

get_parameters "$@"

[ "$_VERBOSE" = true ] && set -x
require_cmd "${_REQUIRED_COMMANDS[@]}"

case "$_ACTION" in
get-session) get_session || die "No ${_TERMINAL_PATTERN} tmux client found" ;;
*) move_window ;;
esac
