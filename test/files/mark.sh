#!/bin/sh
# A filter for troff .pi cases: marks each line of the ditroff.
sed "s/^/P: /"
