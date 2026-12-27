#!/bin/bash
# Stolen from Faboslav
# https://github.com/Faboslav/friends-and-foes/blob/master/.github/scripts/generate-publish-matrix.sh
#
# Optionally restrict what gets published via a line in the release notes:
#
#   publish: fabric@1.21.1, neoforge@1.21.1
#
# Loader and Minecraft version may be separated by "@", ":" or "=".
# The line may also be hidden inside an HTML comment:
#
#   <!-- publish: fabric@1.21.1, neoforge@1.21.1 -->
#
# If no "publish:" line is present, every enabled loader/version is published.

release_notes="${RELEASE_NOTES:-}"

publish_spec=""
if [[ -n "$release_notes" ]]; then
    cleaned_notes=$(printf '%s\n' "$release_notes" | sed 's/<!--//g; s/-->//g')
    publish_spec=$(printf '%s\n' "$cleaned_notes" \
        | sed -n 's/^[[:space:]]*[Pp][Uu][Bb][Ll][Ii][Ss][Hh][[:space:]]*:[[:space:]]*//p' \
        | head -n 1 \
        | sed 's/[[:space:]]*$//')
fi

declare -a publish_pairs=()
if [[ -n "$publish_spec" ]]; then
    normalized_spec=${publish_spec//,/ }
    for token in $normalized_spec; do
        if [[ "$token" =~ ^([A-Za-z0-9_-]+)[@:=](.+)$ ]]; then
            loader=$(echo "${BASH_REMATCH[1]}" | tr '[:upper:]' '[:lower:]')
            version="${BASH_REMATCH[2]}"
            publish_pairs+=("${loader}|${version}")
        else
            echo "Ignoring invalid publish entry: $token" >&2
        fi
    done

    if [[ ${#publish_pairs[@]} -eq 0 ]]; then
        echo "Error: publish line in release notes has no valid loader@version entries" >&2
        exit 1
    fi
fi

should_publish() {
    local platform=$1 version=$2

    [[ ${#publish_pairs[@]} -eq 0 ]] && return 0

    local pair
    for pair in "${publish_pairs[@]}"; do
        [[ "$pair" == "${platform}|${version}" ]] && return 0
    done
    return 1
}

matrix_content="{\"include\":["
entry_count=0
enabled_platforms=$(awk -F= '/stonecutter_enabled_platforms/{print $2}' gradle.properties | tr -d ' ')

for platform in $(echo "$enabled_platforms" | tr ',' ' '); do
  versions=$(awk -F= '/stonecutter_enabled_'$platform'_versions/{print $2}' gradle.properties | tr -d ' ')
  for version in $(echo "$versions" | tr ',' ' '); do
    should_publish "$platform" "$version" || continue

    if [[ "$platform" == "fabric" ]]; then
      supported_loaders="\"fabric\",\"quilt\""
    else
      supported_loaders="\"$platform\""
    fi

    matrix_entry="{\"loader\":\"$platform\",\"version\":\"$version\",\"supported_loaders\":[$supported_loaders]},"
    matrix_content+="$matrix_entry"
    entry_count=$((entry_count + 1))
  done
done

if [[ -n "$publish_spec" && "$entry_count" -eq 0 ]]; then
    echo "Error: publish line in release notes did not match any enabled loader/version combination" >&2
    exit 1
fi

matrix_content="${matrix_content%,}]}"
echo "Generated matrix: $matrix_content"
echo "matrix=$matrix_content" >> $GITHUB_OUTPUT
