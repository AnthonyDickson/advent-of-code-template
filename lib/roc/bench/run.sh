#!/usr/bin/env bash
# Time every grammar on its corpora in both styles, after checking that the
# two styles agree, and print parse throughput in MB/s.
#
#     ./run.sh [--only <grammar>] [hyperfine args...]
#
# Each corpus is timed with `read`, which only reads the file, as a baseline:
# throughput is the corpus size over (mean - baseline mean), so it measures
# parsing and building the result, not process start-up or file I/O. Extra
# arguments go to every hyperfine run, such as `--runs 50`.
set -euo pipefail

cd "$(dirname "$0")"

only=""
if [[ ${1:-} == --only ]]; then
	only=$2
	shift 2
fi

corpora=(
	points:points.txt
	numbers:numbers.txt
	ops:ops.txt
	grid:grid.txt
	json:canada.json
	json:citm_catalog.json
	json:twitter.json
	html:servo.html
)

results=$(mktemp -d)
trap 'rm -rf "$results"' EXIT

printf '%-8s %-18s %9s %11s %11s %7s %8s %8s\n' grammar corpus bytes direct combinator ratio 'RSS dir' 'RSS comb'

for entry in "${corpora[@]}"; do
	grammar=${entry%%:*}
	file=corpora/${entry#*:}

	if [[ -n $only && $grammar != "$only" ]]; then
		continue
	fi

	direct=$(./bench "$grammar" direct "$file")
	combinator=$(./bench "$grammar" combinator "$file")
	if [[ $direct != "$combinator" ]]; then
		echo "$grammar $file: the styles disagree: direct '$direct', combinator '$combinator'" >&2
		exit 1
	fi

	csv=$results/$grammar-$(basename "$file").csv
	hyperfine --style none --warmup 3 --export-csv "$csv" "$@" \
		"./bench read - $file" "./bench $grammar direct $file" "./bench $grammar combinator $file" >/dev/null

	# Rows after the header: read, direct, combinator. Columns are found by
	# name, and times are in seconds and memory in bytes.
	awk -F, -v grammar="$grammar" -v corpus="${entry#*:}" -v bytes="$(wc -c <"$file")" '
		NR == 1 { for (i = 1; i <= NF; i++) column[$i] = i; next }
		{ mean[NR - 1] = $column["time_wall_clock_mean"]; rss[NR - 1] = $column["memory_peak_resident_max"] }
		END {
			direct = bytes / (mean[2] - mean[1]) / 1e6
			combinator = bytes / (mean[3] - mean[1]) / 1e6
			printf "%-8s %-18s %9d %6.0f MB/s %6.0f MB/s %6.0f%% %5.0f MB %5.0f MB\n", grammar, corpus, bytes, direct, combinator, 100 * combinator / direct, rss[2] / 1e6, rss[3] / 1e6
		}' "$csv"
done
