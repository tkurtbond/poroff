MODULE RefInv;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* RefInv: an inverted index of keys, as inv makes it from mkey's
   lines: the files .ia (the hash table), .ib (the lists of records
   for each hash), .ic (the records' places) and, with -d, .id (their
   keys).

   Ported from heirloom-doctools' refer/inv2.c (newkeys), refer/inv3.c
   (getargs), refer/inv5.c (recopy) and refer/inv6.c (whash, putl),
   and the sorts inv1.c's main runs, at 2e9b0c6, under their licence, the Regents of the
   University of California's (LICENSE.d/BERKELEY.LICENSE). Their
   header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "inv2.c	1.3	05/06/02 SMI"
	from OpenSolaris "inv3.c	1.3	05/06/02 SMI"
	from OpenSolaris "inv5.c	1.3	05/06/02 SMI"
	from OpenSolaris "inv6.c	1.3	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps:
   - Each line of keys is a name, a tab, and keys parted by blanks and
     tabs. The name goes on a line of .ic (with -d, ";start,length" of
     the keys in .id after it), and each key, as "hash place", the
     hash being refer's (RefKeys.Hash) modulo the table's size and the
     place the name's in .ic, on a line to be sorted; keys that are
     nothing (the rest of the line empty) hash to 0.
   - The lines are sorted as text (sort(1) in the C, here in the
     process: #6b), so a place of seven digits sorts before one of six
     and a hash of five digits before one of four.
   - .ib holds, for each hash in turn, its places, each once, and -1
     after them, all as longs; .ia the table's size and 1 (longs are
     always used) as ints, the place in .ib of each hash's list as
     longs, and the number of places in each list as ints, but the
     last list's, which is always 0. The machine's sizes and byte
     order are used (#5a).
   - The counts inv -v prints are the lines sorted, the hashes after
     the first that have keys (one fewer than all if hash 0 has keys),
     and the lines of keys.
   - An index added to (inv's -a, its default) has its old lists made
     lines again, "hash place" for each place in each hash's list in
     turn, the table's size the old .ia's (recopy, saying "Changing
     hash value to old" if it isn't the one asked for); the new lines
     are sorted, and the two merged, as sort -m merges them, the old
     first, before .ia and .ib are written again from them all. Places
     in the old lists are kept as they were, so a place seen twice in
     a hash's list is written once only if the two meet.

   What poroff does differently:
   - A line of keys is read whole, where the C reads 1249 bytes and
     the rest by getc, keys parted by blanks only, dropping the last.
     A line with no tab is taken as one with a tab before its newline,
     and a last line with no newline as ending, where the C reads past
     the line and for ever (decision 11). inv's own command reads its
     lines the same way (PLAN.md, Phase 13.2).
   - An old list read to the end of .ib ends there, where getl's long
     is then the last one read, so the C reads for ever; an .ia cut
     short has no table, or a smaller one (decision 11). *)

IMPORT S := RoffStrings, T := RefText, RefKeys;

TYPE
  Index* = RECORD
    ia*, ib*, ic*, id*: T.Buffer;
    keys*: LONGINT;	(* the key lines sorted *)
    hashes*: LONGINT;	(* the hashes used, as the C counts them *)
    docs*: LONGINT	(* the lines of keys *)
  END;

  Lines = POINTER TO ARRAY OF S.String;

  (* An old index's lists, as lines, for Make to add to *)
  Old* = RECORD
    lines: Lines;
    n: LONGINT;
    nhash*: LONGINT	(* the old table's size *)
  END;

VAR
  lines: Lines;
  nlines: LONGINT;

PROCEDURE Append(VAR to: Lines; VAR n: LONGINT; b: T.Buffer);
  VAR a: Lines; i: LONGINT;
BEGIN
  IF n = LEN(to^) THEN
    a := to; NEW(to, 2 * LEN(a^));
    FOR i := 0 TO n - 1 DO to[i] := a[i] END
  END;
  to[n] := T.Copy(b); INC(n)
END Append;

PROCEDURE AddLine(b: T.Buffer);
BEGIN
  Append(lines, nlines, b)
END AddLine;

(* Whether a sorts before b, byte by byte, as sort(1) under C.UTF-8 *)
PROCEDURE Before(a, b: S.String): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (a[i] # 0X) & (a[i] = b[i]) DO INC(i) END;
  RETURN a[i] < b[i]
END Before;

(* lines[0 .. nlines-1] sorted, by merging *)
PROCEDURE Sort;
  VAR tmp: Lines;

  PROCEDURE Merge(lo, hi: LONGINT);
    VAR mid, i, j, k: LONGINT;
  BEGIN
    IF hi - lo > 1 THEN
      mid := (lo + hi) DIV 2; Merge(lo, mid); Merge(mid, hi);
      i := lo; j := mid; k := lo;
      WHILE k < hi DO
        IF (j >= hi) OR (i < mid) & ~Before(lines[j], lines[i]) THEN
          tmp[k] := lines[i]; INC(i)
        ELSE tmp[k] := lines[j]; INC(j)
        END;
        INC(k)
      END;
      FOR k := lo TO hi - 1 DO lines[k] := tmp[k] END
    END
  END Merge;

BEGIN
  NEW(tmp, nlines + 1); Merge(0, nlines)
END Sort;

(* The keys' lines, as newkeys: .ic's (and .id's) lines into x, and
   the lines to sort into lines; lp is .ic's length before them *)
PROCEDURE NewKeys(keys-: ARRAY OF CHAR; len: LONGINT; nhash: INTEGER; keep: BOOLEAN;
    lp: LONGINT; VAR x: Index);
  VAR pos, start, tab, end, i, j, ld, lt, n: LONGINT; key, line: T.Buffer;

  PROCEDURE Key(from, to: LONGINT);
    VAR h: HUGEINT;
  BEGIN
    T.Clear(key); T.Bytes(key, keys, from, to - from);
    h := RefKeys.Hash(key.s^) MOD nhash;
    T.Clear(line); T.Int(line, h, 4); T.Char(line, " "); T.Int(line, lp, 6);
    T.Char(line, 0AX); AddLine(line)
  END Key;

BEGIN
  key := T.New(); line := T.New(); ld := 0; pos := 0;
  WHILE pos < len DO
    start := pos;
    WHILE (pos < len) & (keys[pos] # 0AX) DO INC(pos) END;
    end := pos;	(* the newline, or the end *)
    IF pos < len THEN INC(pos) END;
    tab := start;
    WHILE (tab < end) & (keys[tab] # 9X) DO INC(tab) END;
    T.Bytes(x.ic, keys, start, tab - start);
    lt := 0;
    IF keep THEN
      (* the keys, newline and all, in .id *)
      IF tab < end THEN n := pos - tab - 1 ELSE n := pos - end END;
      T.Clear(line); T.Char(line, ";"); T.Int(line, ld, 0);
      T.Char(line, ","); T.Int(line, n, 0);
      lt := line.len; T.String(x.ic, line.s^);
      IF tab < end THEN T.Bytes(x.id, keys, tab + 1, n)
      ELSE T.Bytes(x.id, keys, end, n)
      END;
      INC(ld, n)
    END;
    T.Char(x.ic, 0AX);
    (* the keys, as getargs: the first from just after the tab, even if
       a blank begins it, then one after each run of blanks and tabs
       that the line doesn't end with *)
    IF tab < end THEN i := tab + 1 ELSE i := end END;
    LOOP
      j := i;
      WHILE (j < end) & (keys[j] # " ") & (keys[j] # 9X) DO INC(j) END;
      Key(i, j);
      IF j = end THEN EXIT END;
      WHILE (j < end) & ((keys[j] = " ") OR (keys[j] = 9X)) DO INC(j) END;
      IF j = end THEN EXIT END;
      i := j
    END;
    INC(lp, tab - start + lt + 1);
    INC(x.docs)
  END
END NewKeys;

(* The value of the digits at s[i ..], i after them and a blank *)
PROCEDURE Number(s: S.String; VAR i: LONGINT): LONGINT;
  VAR n: LONGINT;
BEGIN
  WHILE s[i] = " " DO INC(i) END;
  n := 0;
  WHILE (s[i] >= "0") & (s[i] <= "9") DO n := n * 10 + ORD(s[i]) - ORD("0"); INC(i) END;
  RETURN n
END Number;

(* .ia and .ib from the sorted lines, as whash *)
PROCEDURE WHash(nhash: INTEGER; VAR x: Index);
  VAR hpt: POINTER TO ARRAY OF LONGINT; hfreq: POINTER TO ARRAY OF INTEGER;
    hash, k, point, opoint, lp, i, p: LONGINT; ct: INTEGER;
BEGIN
  NEW(hpt, nhash + 1); NEW(hfreq, nhash);
  FOR i := 0 TO nhash DO hpt[i] := 0 END;
  FOR i := 0 TO nhash - 1 DO hfreq[i] := 0 END;
  hash := 0; lp := 0; ct := 0; opoint := -1;
  FOR i := 0 TO nlines - 1 DO
    INC(x.keys);
    p := 0; k := Number(lines[i], p); point := Number(lines[i], p);
    IF hash < k THEN
      INC(x.hashes);
      T.PutLong(x.ib, -1);
      hfreq[hash] := ct;
      WHILE hash < k DO INC(hash); hpt[hash] := lp; hfreq[hash] := 0 END;
      INC(lp, SIZE(LONGINT)); hpt[hash] := lp;
      opoint := -1; ct := 0
    END;
    IF point # opoint THEN
      opoint := point; T.PutLong(x.ib, point);
      INC(lp, SIZE(LONGINT)); INC(ct)
    END
  END;
  T.PutLong(x.ib, -1);
  WHILE hash < nhash DO INC(hash); hpt[hash] := lp END;
  T.PutInt(x.ia, nhash); T.PutInt(x.ia, 1);
  FOR i := 0 TO nhash - 1 DO T.PutLong(x.ia, hpt[i]) END;
  FOR i := 0 TO nhash - 1 DO T.PutInt(x.ia, hfreq[i]) END
END WHash;

(* The old index's lists, from its .ia and .ib, as recopy: the lines
   "hash place" for each place in each hash's list, the hashes in
   turn, into old, and old.nhash the size of its table: the hashes
   whose place in .ib .ia holds whole *)
PROCEDURE Recopy*(ia, ib: T.Buffer; VAR old: Old);
  VAR n, long: INTEGER; i, lp, k, size: LONGINT; x: INTEGER; line: T.Buffer;
    ok: BOOLEAN;
BEGIN
  NEW(old.lines, 64); old.n := 0; line := T.New();
  IF ~T.GetInt(ia.s^, ia.len, 0, n) THEN n := 0 END;
  IF ~T.GetInt(ia.s^, ia.len, SIZE(INTEGER), long) THEN long := 0 END;
  IF long # 0 THEN size := SIZE(LONGINT) ELSE size := SIZE(INTEGER) END;
  (* fread gives back the slots read whole *)
  IF n < 0 THEN n := 0 END;
  IF (ia.len - 2 * SIZE(INTEGER)) DIV size < n THEN
    n := SHORT((ia.len - 2 * SIZE(INTEGER)) DIV size);
    IF n < 0 THEN n := 0 END
  END;
  old.nhash := n;
  FOR i := 0 TO n - 1 DO
    IF long # 0 THEN ok := T.GetLong(ia.s^, ia.len, 2 * SIZE(INTEGER) + i * size, lp)
    ELSE ok := T.GetInt(ia.s^, ia.len, 2 * SIZE(INTEGER) + i * size, x); lp := x
    END;
    LOOP
      IF long # 0 THEN
        IF ~T.GetLong(ib.s^, ib.len, lp, k) THEN EXIT END
      ELSE
        (* the C reads a short index's lists with fgetc, a byte at a
           time, to the end of .ib *)
        IF lp >= ib.len THEN EXIT END;
        k := ORD(ib.s[lp])
      END;
      IF k = -1 THEN EXIT END;
      IF long # 0 THEN INC(lp, size) ELSE INC(lp) END;
      T.Clear(line); T.Int(line, i, 4); T.Char(line, " "); T.Int(line, k, 6);
      T.Char(line, 0AX); Append(old.lines, old.n, line)
    END
  END
END Recopy;

(* The sorted lines merged with old's, as sort -m merges two files:
   the lesser of the two first lines first, old's if they are the
   same *)
PROCEDURE Merge(VAR old: Old);
  VAR all: Lines; i, j, k: LONGINT;
BEGIN
  NEW(all, nlines + old.n + 1);
  i := 0; j := 0; k := 0;
  WHILE (i < old.n) OR (j < nlines) DO
    IF (j >= nlines) OR (i < old.n) & ~Before(lines[j], old.lines[i]) THEN
      all[k] := old.lines[i]; INC(i)
    ELSE all[k] := lines[j]; INC(j)
    END;
    INC(k)
  END;
  lines := all; nlines := k
END Merge;

(* The index of the key lines keys[0 .. len-1], with a table of nhash
   (more than 0) hashes, and the lists of old (if not NIL) too; with
   keep, its .id too. lp is the length of the .ic it is to be added
   to, 0 for a new one *)
PROCEDURE Update*(keys-: ARRAY OF CHAR; len: LONGINT; nhash: INTEGER; keep: BOOLEAN;
    lp: LONGINT; VAR old: Old; VAR x: Index);
BEGIN
  x.ia := T.New(); x.ib := T.New(); x.ic := T.New(); x.id := T.New();
  x.keys := 0; x.hashes := 0; x.docs := 0;
  NEW(lines, 64); nlines := 0;
  NewKeys(keys, len, nhash, keep, lp, x);
  Sort;
  IF old.n > 0 THEN Merge(old) END;
  WHash(nhash, x);
  lines := NIL
END Update;

(* The index of the key lines keys[0 .. len-1], new, as Update makes
   it *)
PROCEDURE Make*(keys-: ARRAY OF CHAR; len: LONGINT; nhash: INTEGER; keep: BOOLEAN;
    lp: LONGINT; VAR x: Index);
  VAR none: Old;
BEGIN
  none.lines := NIL; none.n := 0; none.nhash := nhash;
  Update(keys, len, nhash, keep, lp, none, x)
END Make;

END RefInv.
