#!/bin/sh
# Prints Mile.Project.Version.h for the version in NanaZip.Project.Version.props.
# The build number is the day count since the project's creation date, the same
# rule NanaZip.Project.props applies on Windows.
set -eu
prop() { sed -n "s:.*<$1>\(.*\)</$1>.*:\1:p" "$2" | tr -d '\r'; }
major=$(prop NanaZipMajorVersion "$1")
minor=$(prop NanaZipMinorVersion "$1")
built=$(prop NanaZipBuildNumberDate "$1")
display=$(prop NanaZipDisplayVersion "$1")
epoch() { date -j -u -f '%Y-%m-%d %H:%M:%S' "$1 00:00:00" +%s; }
build=$(( ($(epoch "$built") - $(epoch 2021-08-31)) / 86400 ))
version="$major.$minor.$build.0"
cat <<EOF
#ifndef MILE_PROJECT_VERSION
#define MILE_PROJECT_VERSION
#define MILE_PROJECT_VERSION_UTF8_STRING "$major.$minor Preview, version $display ($version)"
#define MILE_PROJECT_DOT_VERSION_STRING "$version"
#endif
EOF
