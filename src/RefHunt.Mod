MODULE RefHunt;
(* RefHunt: refer's search of a database, an inverted index (made by
   inv, RefInv) or a plain file of references, for the records holding
   a query's words.

   Ported from heirloom-doctools' refer/glue1.c (huntmain, todir,
   setfrom), refer/glue4.c (grepcall), refer/hunt2.c (doquery, hcomp,
   hexch), refer/hunt3.c (getq), refer/hunt5.c (result), refer/hunt6.c
   (baddrop), refer/hunt7.c (findline), refer/hunt8.c (makefgrep,
   ckexist, iopen) and refer/shell.c (shell), at 2e9b0c6, under their
   licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Their header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "glue1.c	1.4	05/06/02 SMI"
	from OpenSolaris "glue4.c	1.3	05/06/02 SMI"
	from OpenSolaris "hunt2.c	1.3	05/06/02 SMI"
	from OpenSolaris "hunt3.c	1.3	05/06/02 SMI"
	from OpenSolaris "hunt5.c	1.3	05/06/02 SMI"
	from OpenSolaris "hunt6.c	1.3	05/06/02 SMI"
	from OpenSolaris "hunt7.c	1.3	05/06/02 SMI"
	from OpenSolaris "hunt8.c	1.3	05/06/02 SMI"
	from OpenSolaris "shell.c	1.3	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   How a search goes, as the C's:
   - The database's name is parted at its last slash: the directory is
     where the database's files are, and the names in its key lists
     are taken from (the C changes to it; poroff puts it before them),
     and is put before the names written out.
   - With an index (name.ib readable), the query's words, the runs of
     letters and digits, each cut to six, case kept, are hashed, the
     hashes sorted from the least used, and the lists of records of
     the first hash read (to 1000 records, lmaster) and kept where the
     others' lists hold them too. Each record left is read (findline,
     through .ic's file:start,length) and kept if its text holds all
     the words (RefFgrep, the text in lower case, the words not), its
     text written if it is among the first full kept. A file newer
     than the index is not read: it is searched by its keys after the
     index (fgnames), the list of such files kept from search to
     search.
   - With no index, the file itself is searched by its keys (mkey's),
     the query split at blanks only, its words in lower case and cut
     to six; the names of the records found are written.

   What poroff does differently:
   - Each query is read afresh, where getq reads only the first query
     given as a string (PLAN.md, Phase 13.1, #1b).
   - A query's words are made distinct, so a word given twice is
     asked for once, where the C asks for it twice and fgrep finds it
     once, so the query finds nothing (chunk 1's #1b).
   - A plain database's keys are made in memory, as mkey would make
     them, when it is first searched; no .ig is read or written, and
     its date is when they were made (#7b).
   - The database kept from search to search is known by its whole
     name, where the C compares the name without its directory, cut
     to 29 bytes, so -p a/Ind -p b/Ind searches a's twice (chunk 1's
     #5b).
   - The date a record's file is judged by is its database's own,
     where makefgrep sets it to the time of the search after making a
     stale file's keys, so the next searches of a kept index read that
     file at the index's old places (chunk 1's #6b).
   - A query word beginning with "-" is a word, where grepcall gives
     it to fgrep among its options (chunk 1's #7b).
   - A record whose .ic line names no file gives nothing, where
     findline reads it from standard input, the document's, and then
     reopens standard input on the next record's file, so refer
     reads the database as the rest of the document (chunk 1's #8c).
   - The index is read whole; lists, lines, paths, queries and records
     are of any length, where the C stops at 50 query words, 100
     fgnames' bytes, 99 bytes of an .ic line or a key list's, and
     aborts on a record of 1000 bytes and more, or on a list longer
     than 1000 when only some of the words must be found (#4b). A list
     read past the end of .ib ends there, an .ia too short gives 0s
     for its missing slots, and bytes read past the end of a file are
     0X, where the C reads what was there before (decision 11). *)

IMPORT S := RoffStrings, T := RefText, RefKeys, RefFgrep, RoffDiag, RoffOut,
  UnixFiles, UnixErrors, Clocks, Instants;

CONST
  Lmaster = 1000;	(* the records read from the first list, lmaster *)
  TxtLen = 1000;	(* what findline reads with no length, TXTLEN *)

TYPE
  Words* = POINTER TO ARRAY OF S.String;
  Hits* = POINTER TO ARRAY OF LONGINT;

  (* A database, as huntmain keeps it from search to search *)
  Database = POINTER TO DatabaseDesc;
  DatabaseDesc = RECORD
    name: S.String;	(* as given, the C's oldname *)
    date: HUGEINT;	(* .ib's time, or when the keys were made *)
    inverted: BOOLEAN;	(* typeindex 1, not 2 *)
    ia, ib, ic: T.Buffer;	(* the index *)
    nhash: LONGINT;
    long: BOOLEAN;	(* iflong: lists of longs, not ints *)
    hfrflg: BOOLEAN	(* all of hfreq is there *)
  END;

  Options* = RECORD
    full*: LONGINT;	(* the records written whole, -F *)
    tags*: LONGINT;	(* the records' names written, -T *)
    falseDrops*: BOOLEAN;	(* records kept unchecked, -a *)
    colevel*: LONGINT	(* the words that may be missing, -C *)
  END;

VAR
  usedir-: S.String;	(* the database's directory, "" if none *)
  indexDate*: HUGEINT;	(* the index's time, indexdate *)
  keepOld*: BOOLEAN;	(* files newer than the index searched by keys *)
  db: Database;
  hh: Hits;	(* the words' hashes, kept *)
  fgnames: Words;	(* the files newer than their index *)
  nfg: LONGINT;
  reached: LONGINT;	(* the most words a record held, -C *)
  file: RECORD	(* the last file findline read *)
    path: S.String; modified: LONGINT; text: T.Buffer; ok: BOOLEAN
  END;

(* -F's and -T's letter, as setfrom *)
PROCEDURE SetFrom*(c: CHAR): LONGINT;
BEGIN
  IF (c >= "1") & (c <= "9") THEN RETURN ORD(c) - ORD("0")
  ELSIF (c = "n") OR (c = "0") THEN RETURN 0
  ELSE RETURN 1000
  END
END SetFrom;

PROCEDURE Defaults*(VAR o: Options);
BEGIN
  o.full := 1000; o.tags := 0; o.falseDrops := FALSE; o.colevel := 0
END Defaults;

(* "Error: " and msg and arg, as err, and exit status 1 *)
PROCEDURE Error(msg-, arg-, tail-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String("Error: "); RoffDiag.String(msg);
  RoffDiag.String(arg); RoffDiag.String(tail); RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Exit(1)
END Error;

(* The directory part of name made usedir, and the rest given back, as
   todir *)
PROCEDURE ToDir*(name-: ARRAY OF CHAR): S.String;
  VAR i, n: LONGINT;
BEGIN
  n := S.Length(name); i := n - 1;
  WHILE (i >= 0) & (name[i] # "/") DO DEC(i) END;
  IF i < 0 THEN usedir := S.New(""); RETURN S.New(name) END;
  IF i = 0 THEN usedir := S.New("/") ELSE usedir := S.Sub(name, 0, i) END;
  RETURN S.Sub(name, i + 1, n - i - 1)
END ToDir;

(* name as the C opens it, from inside usedir *)
PROCEDURE Path(name-: ARRAY OF CHAR): S.String;
BEGIN
  IF (usedir[0] = 0X) OR (name[0] = "/") THEN RETURN S.New(name) END;
  RETURN S.Concat3(usedir^, "/", name)
END Path;

PROCEDURE Readable(path-: ARRAY OF CHAR): BOOLEAN;
  VAR b: T.Buffer;
BEGIN
  b := T.New(); RETURN T.ReadFile(path, b)
END Readable;

(* When the file at path was last changed; FALSE if it can't be told *)
PROCEDURE Modified(path-: ARRAY OF CHAR; VAR t: LONGINT): BOOLEAN;
  VAR info: UnixFiles.Info; err: UnixErrors.Error; p: S.String;
BEGIN
  p := S.New(path);
  IF UnixFiles.Status(p^, info, err) THEN t := info.modified; RETURN TRUE END;
  t := 0; RETURN FALSE
END Modified;

PROCEDURE Now(): HUGEINT;
  VAR t: Instants.Instant;
BEGIN
  Clocks.Now(t); RETURN Instants.UnixSeconds(t)
END Now;

PROCEDURE Add(VAR a: Words; VAR n: LONGINT; s: S.String);
  VAR b: Words; i: LONGINT;
BEGIN
  IF a = NIL THEN NEW(a, 8) END;
  IF n = LEN(a^) THEN
    b := a; NEW(a, 2 * n);
    FOR i := 0 TO n - 1 DO a[i] := b[i] END
  END;
  a[n] := s; INC(n)
END Add;

PROCEDURE Grow(VAR a: Hits; n: LONGINT);
  VAR b: Hits; i: LONGINT;
BEGIN
  IF n >= LEN(a^) THEN
    b := a; NEW(a, 2 * n);
    FOR i := 0 TO LEN(b^) - 1 DO a[i] := b[i] END
  END
END Grow;

(* The value of digits at s[i] after blanks, as %ld; FALSE if none *)
PROCEDURE Long(s-: ARRAY OF CHAR; VAR i: LONGINT; VAR x: LONGINT): BOOLEAN;
  VAR neg: BOOLEAN; start: LONGINT;
BEGIN
  WHILE S.IsSpace(s[i]) DO INC(i) END;
  neg := (s[i] = "-");
  IF (s[i] = "-") OR (s[i] = "+") THEN INC(i) END;
  start := i; x := 0;
  WHILE T.IsDigit(s[i]) DO x := x * 10 + ORD(s[i]) - ORD("0"); INC(i) END;
  IF neg THEN x := -x END;
  RETURN i > start
END Long;

(* The query's words in s[pos ..], to a newline, as getq: runs of
   letters and digits, each cut to six. From a string (str), a byte
   above 127 or a 0X ends the query, as the C's signed char does;
   else a 0X ends it and other bytes part words *)
PROCEDURE GetQuery*(s-: ARRAY OF CHAR; len: LONGINT; str: BOOLEAN; VAR pos: LONGINT;
    VAR words: Words; VAR n: LONGINT);
  VAR w: T.Buffer; las: LONGINT; c: CHAR;
BEGIN
  n := 0; w := T.New(); las := 0;
  LOOP
    IF pos >= len THEN EXIT END;
    c := s[pos]; INC(pos);
    IF (c = 0X) OR str & (c >= 80X) OR (c = 0AX) THEN EXIT END;
    IF T.IsAlnum(c) THEN
      IF las < 6 THEN T.Char(w, c) END;
      INC(las)
    ELSIF las > 0 THEN Add(words, n, T.Copy(w)); T.Clear(w); las := 0
    END
  END;
  IF las > 0 THEN Add(words, n, T.Copy(w)) END
END GetQuery;

(* words[0 .. n-1] made distinct, the first of each kept *)
PROCEDURE Distinct(words: Words; VAR n: LONGINT);
  VAR i, j, k: LONGINT; dup: BOOLEAN;
BEGIN
  k := 0;
  FOR i := 0 TO n - 1 DO
    dup := FALSE;
    FOR j := 0 TO k - 1 DO
      IF S.Equal(words[j]^, words[i]^) THEN dup := TRUE END
    END;
    IF ~dup THEN words[k] := words[i]; INC(k) END
  END;
  n := k
END Distinct;

(* The long (or int, if the index's lists are of ints) at pos in b; -1
   if b ends before it, as getl or getw at the end of the file *)
PROCEDURE Get(b: T.Buffer; long: BOOLEAN; pos: LONGINT): LONGINT;
  VAR l: LONGINT; i: INTEGER;
BEGIN
  IF long THEN
    IF T.GetLong(b.s^, b.len, pos, l) THEN RETURN l END
  ELSIF T.GetInt(b.s^, b.len, pos, i) THEN RETURN i
  END;
  RETURN -1
END Get;

PROCEDURE Size(long: BOOLEAN): LONGINT;
BEGIN
  IF long THEN RETURN SIZE(LONGINT) ELSE RETURN SIZE(INTEGER) END
END Size;

(* hpt[i], where hash i's list begins in .ib *)
PROCEDURE Hpt(d: Database; i: LONGINT): LONGINT;
  VAR l: LONGINT;
BEGIN
  IF T.GetLong(d.ia.s^, d.ia.len, 2 * SIZE(INTEGER) + i * SIZE(LONGINT), l) THEN
    RETURN l
  END;
  RETURN 0
END Hpt;

(* hfreq[i], the records in hash i's list *)
PROCEDURE Hfreq(d: Database; i: LONGINT): LONGINT;
  VAR x: INTEGER;
BEGIN
  IF T.GetInt(d.ia.s^, d.ia.len,
      2 * SIZE(INTEGER) + d.nhash * SIZE(LONGINT) + i * SIZE(INTEGER), x) THEN
    RETURN x
  END;
  RETURN 0
END Hfreq;


(* The records holding the words (or all but colevel of them), into
   master, as doquery; their number *)
PROCEDURE DoQuery(d: Database; o: Options; words: Words; nitem: LONGINT;
    VAR master: Hits): LONGINT;
  VAR coord, prevcoord, prevdrop, a: Hits; i, j, g, nf, nterm, best, lp, k,
    igap, imax, t, size: LONGINT; exchanged: BOOLEAN;
BEGIN
  IF d.nhash <= 0 THEN RETURN 0 END;	(* the C divides by 0 *)
  IF LEN(hh^) < nitem THEN
    a := hh; NEW(hh, nitem);
    FOR i := 0 TO LEN(a^) - 1 DO hh[i] := a[i] END
  END;
  (* with no words, hh[0] is the last query's first, as the C's *)
  FOR i := 0 TO nitem - 1 DO hh[i] := SHORT(RefKeys.Hash(words[i]^) MOD d.nhash) END;
  (* the least used hashes first, as shell with hcomp and hexch *)
  IF d.hfrflg THEN
    igap := nitem;
    WHILE igap > 1 DO
      igap := igap DIV 2; imax := nitem - igap;
      REPEAT
        exchanged := FALSE;
        FOR i := 0 TO imax - 1 DO
          IF Hfreq(d, hh[i]) > Hfreq(d, hh[i + igap]) THEN
            t := hh[i]; hh[i] := hh[i + igap]; hh[i + igap] := t; exchanged := TRUE
          END
        END
      UNTIL ~exchanged
    END
  END;
  size := Size(d.long);
  NEW(coord, LEN(master^));
  lp := Hpt(d, hh[0]); i := 0;
  LOOP
    IF i >= Lmaster THEN EXIT END;
    Grow(master, i); Grow(coord, i);
    master[i] := Get(d.ib, d.long, lp); INC(lp, size); coord[i] := 1;
    IF master[i] = -1 THEN EXIT END;
    INC(i)
  END;
  nf := i;
  IF o.colevel > 0 THEN NEW(prevdrop, nf + 1); NEW(prevcoord, nf + 1)
  ELSE prevdrop := master; prevcoord := coord	(* g never passes j *)
  END;
  FOR nterm := 1 TO nitem - 1 DO
    IF o.colevel > 0 THEN
      IF LEN(prevdrop^) < nf THEN NEW(prevdrop, nf); NEW(prevcoord, nf) END;
      FOR j := 0 TO nf - 1 DO prevdrop[j] := master[j]; prevcoord[j] := coord[j] END
    END;
    lp := Hpt(d, hh[nterm]); g := 0; j := 0;
    LOOP
      k := Get(d.ib, d.long, lp); INC(lp, size);
      IF k = -1 THEN EXIT END;
      WHILE (j < nf) & (prevdrop[j] < k) DO
        IF prevcoord[j] + o.colevel <= nterm THEN INC(j)
        ELSE
          Grow(master, g); Grow(coord, g);
          master[g] := prevdrop[j]; coord[g] := prevcoord[j]; INC(g); INC(j)
        END
      END;
      IF (o.colevel = 0) & (j >= nf) THEN EXIT END;
      IF (j < nf) & (prevdrop[j] = k) THEN
        Grow(master, g); Grow(coord, g);
        master[g] := k; coord[g] := prevcoord[j] + 1; INC(g); INC(j)
      ELSIF o.colevel >= nterm THEN
        Grow(master, g); Grow(coord, g);
        master[g] := k; coord[g] := 1; INC(g)
      END
    END;
    IF o.colevel > 0 THEN
      (* the C tests the record's place, not its count, here *)
      WHILE j < nf DO
        IF prevdrop[j] + o.colevel > nterm THEN
          Grow(master, g); Grow(coord, g);
          master[g] := prevdrop[j]; coord[g] := prevcoord[j]; INC(g)
        END;
        INC(j)
      END
    END;
    nf := g
  END;
  IF o.colevel > 0 THEN
    best := 0;
    FOR j := 0 TO nf - 1 DO IF coord[j] > best THEN best := coord[j] END END;
    reached := best; g := 0;
    FOR j := 0 TO nf - 1 DO
      IF coord[j] = best THEN master[g] := master[j]; INC(g) END
    END;
    nf := g
  END;
  RETURN nf
END DoQuery;

(* The line of .ic at lp, its newline kept, as fgets; empty past the
   end, where the C keeps the last line read (decision 11) *)
PROCEDURE IcLine(d: Database; lp: LONGINT; line: T.Buffer);
  VAR i: LONGINT;
BEGIN
  T.Clear(line);
  IF (lp < 0) OR (lp >= d.ic.len) THEN RETURN END;
  i := lp;
  WHILE (i < d.ic.len) & (d.ic.s[i] # 0AX) DO INC(i) END;
  IF i < d.ic.len THEN INC(i) END;
  T.Bytes(line, d.ic.s^, lp, i - lp)
END IcLine;

(* line cut at the first of the bytes a or b *)
PROCEDURE Cut(line: T.Buffer; a, b: CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < line.len) & (line.s[i] # a) & (line.s[i] # b) DO INC(i) END;
  IF i < line.len THEN T.Truncate(line, i); RETURN TRUE END;
  RETURN FALSE
END Cut;

(* A file newer than its index, to be searched by its keys *)
PROCEDURE AddFgname(name-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  FOR i := 0 TO nfg - 1 DO
    IF S.Equal(fgnames[i]^, name) THEN RETURN END
  END;
  Add(fgnames, nfg, S.New(name))
END AddFgname;

(* The record named by spec, file:start,length (or file;start,length),
   into out, as findline: its length, or 0 if it can't be read. With
   no start and length, the first outlen bytes of the file. A file
   changed after date (if not 0) is not read: kept for a search by
   its keys if keepOld, else read after a warning *)
PROCEDURE FindLine*(spec-: ARRAY OF CHAR; outlen: LONGINT; date: HUGEINT;
    out: T.Buffer): LONGINT;
  VAR i, j, lp, llen, n, modified: LONGINT; name, path: S.String;
BEGIN
  T.Clear(out);
  i := 0;
  WHILE (spec[i] # 0X) & (spec[i] # "!") DO INC(i) END;
  IF spec[i] = "!" THEN RETURN 0 END;	(* remote, never done *)
  (* An empty name is standard input in the C, which loses the rest
     of the document: no record (#8c) *)
  IF spec[0] = 0X THEN RETURN 0 END;
  i := 0;
  WHILE (spec[i] # 0X) & (spec[i] # ":") & (spec[i] # ";") DO INC(i) END;
  name := S.Sub(spec, 0, i);
  IF spec[i] # 0X THEN j := i + 1 ELSE j := 0 END;
  IF Long(spec, j, lp) & (spec[j] = ",") THEN
    INC(j);
    IF ~Long(spec, j, llen) THEN lp := 0; llen := outlen END
  ELSE lp := 0; llen := outlen
  END;
  path := Path(name^);
  IF ~Modified(path^, modified) THEN RETURN 0 END;
  IF (file.path = NIL) OR ~S.Equal(file.path^, path^) OR (file.modified # modified) THEN
    file.path := path; file.modified := modified;
    file.ok := T.ReadFile(path^, file.text)
  END;
  IF ~file.ok THEN RETURN 0 END;
  IF (modified > date) & (date # 0) THEN
    IF keepOld THEN AddFgname(name^); RETURN 0 END;
    RoffDiag.Start; RoffDiag.String("Warning: index predates file '");
    RoffDiag.String(name^); RoffDiag.String("'"); RoffDiag.Ln; RoffDiag.End
  END;
  IF llen <= 0 THEN RETURN 0 END;	(* the C's callers take it as 0 *)
  IF lp < 0 THEN lp := 0 END;	(* fseek fails, at the start *)
  (* only the bytes before the first 0X are used: past the end, 0X *)
  n := file.text.len - lp;
  IF n > llen THEN n := llen END;
  IF n > 0 THEN T.Bytes(out, file.text.s^, lp, n) END;
  i := 0;
  WHILE (i < out.len) & (out.s[i] # 0X) DO INC(i) END;
  T.Truncate(out, i);
  RETURN llen
END FindLine;

(* The record named by spec into out, as refer's dodeliv: findline
   with no date, from refer's own directory, since a name hunt gives
   back already has the database's directory before it *)
PROCEDURE Deliver*(spec-: ARRAY OF CHAR; outlen: LONGINT; out: T.Buffer): LONGINT;
  VAR save: S.String; n: LONGINT;
BEGIN
  save := usedir; usedir := S.New("");
  n := FindLine(spec, outlen, 0, out);
  usedir := save;
  RETURN n
END Deliver;

(* The records whose text holds the words, kept in master, as
   baddrop; their number. The first full of them are written whole,
   to soutput if not NIL (each over the last), else to standard
   output *)
PROCEDURE BadDrop(d: Database; o: Options; VAR master: Hits; nf: LONGINT;
    words: Words; nitem: LONGINT; soutput: T.Buffer): LONGINT;
  VAR i, g, len, need: LONGINT; res, output: T.Buffer; m: RefFgrep.Machine;
BEGIN
  res := T.New(); output := T.New(); g := 0;
  FOR i := 0 TO nf - 1 DO
    IcLine(d, master[i], res);
    (* .id's keys (auxil) are hunt's, Phase 13.2: refer has none *)
    IF Cut(res, ";", 0AX) THEN END;
    len := FindLine(res.s^, TxtLen, indexDate, output);
    IF len > 0 THEN
      IF o.colevel # 0 THEN need := reached ELSE need := nitem END;
      m := RefFgrep.New(words^, nitem);
      IF RefFgrep.Record(m, output.s^, output.len, need) THEN
        master[g] := master[i]; INC(g);
        IF o.full >= g THEN
          IF soutput = NIL THEN RoffOut.Bytes(output.s^, output.len)
          ELSE T.Clear(soutput); T.Bytes(soutput, output.s^, 0, output.len)
          END
        END
      END
    END
  END;
  RETURN g
END BadDrop;

(* The names of the records master[0 .. nf-1], as result: appended to
   tagout, or written to standard output if it is NIL *)
PROCEDURE Result(d: Database; master: Hits; nf: LONGINT; tagout: T.Buffer);
  VAR i: LONGINT; res: T.Buffer;
BEGIN
  res := T.New();
  FOR i := 0 TO nf - 1 DO
    IcLine(d, master[i], res);
    IF Cut(res, ";", ";") THEN END;
    IF tagout # NIL THEN
      IF (res.s[0] # "/") & (usedir[0] # 0X) THEN
        T.String(tagout, usedir^); T.Char(tagout, "/")
      END;
      T.Bytes(tagout, res.s^, 0, res.len)
    ELSE
      (* with no directory, "/" before the name, as the C's *)
      IF (res.s[0] # "/") OR (usedir[0] = 0X) THEN
        RoffOut.String(usedir^); RoffOut.Char("/")
      END;
      RoffOut.Bytes(res.s^, res.len); RoffOut.Ln
    END
  END
END Result;

(* The keys of the plain database name, as makefgrep makes name.ig:
   FALSE if it can't be read *)
PROCEDURE MakeKeys(name-: ARRAY OF CHAR; keys: T.Buffer): BOOLEAN;
  VAR text: T.Buffer; o: RefKeys.Options; path: S.String;
BEGIN
  T.Clear(keys); text := T.New(); path := Path(name);
  IF ~T.ReadFile(path^, text) THEN RETURN FALSE END;
  RefKeys.Defaults(o);
  RefKeys.File(o, text.s^, text.len, name, keys);
  RETURN TRUE
END MakeKeys;

(* The names of the records in keys whose keys hold the query's
   words, appended to out, as grepcall: the query parted at blanks,
   its words in lower case, cut to six bytes *)
PROCEDURE GrepCall(query-: ARRAY OF CHAR; keys, out: T.Buffer);
  VAR words: Words; n, i, alph, start: LONGINT; w, found: T.Buffer; c: CHAR;
    m: RefFgrep.Machine;
BEGIN
  words := NIL; w := T.New(); n := 0; alph := 0; i := 0;
  LOOP
    c := query[i];
    IF (c = " ") OR (c = 0X) THEN
      IF alph > 0 THEN Add(words, n, T.Copy(w)); T.Clear(w) END;
      alph := 0;
      IF c = 0X THEN EXIT END
    ELSE
      INC(alph);
      IF alph <= 6 THEN T.Char(w, T.Lower(c)) END
    END;
    INC(i)
  END;
  IF words = NIL THEN NEW(words, 1) END;
  m := RefFgrep.New(words^, n);
  found := T.New();
  RefFgrep.Lines(m, keys.s^, keys.len, 0, found);
  i := 0;
  WHILE i < found.len DO
    start := i;
    WHILE (found.s[i] # 9X) & (found.s[i] # 0AX) DO INC(i) END;
    IF usedir[0] # 0X THEN T.String(out, usedir^); T.Char(out, "/") END;
    T.Bytes(out, found.s^, start, i - start); T.Char(out, 0AX);
    WHILE found.s[i] # 0AX DO INC(i) END;
    INC(i)
  END
END GrepCall;

(* The index name.ia, .ib and .ic, read whole into d *)
PROCEDURE OpenIndex(d: Database; name-: ARRAY OF CHAR);
  VAR x: INTEGER; path: S.String; t: LONGINT;

  PROCEDURE Read(ext-: ARRAY OF CHAR; b: T.Buffer);
    VAR p, q: S.String;
  BEGIN
    p := S.Concat(name, ext); q := Path(p^);
    IF ~T.ReadFile(q^, b) THEN Error("Missing expected file ", p^, "") END
  END Read;

BEGIN
  d.ia := T.New(); d.ib := T.New(); d.ic := T.New();
  Read(".ia", d.ia); Read(".ib", d.ib); Read(".ic", d.ic);
  path := Path(name); path := S.Concat(path^, ".ib");
  IF Modified(path^, t) THEN d.date := t ELSE d.date := 0 END;
  (* a header cut short gives no hashes, where the C keeps the last
     index's (decision 11) *)
  IF T.GetInt(d.ia.s^, d.ia.len, 0, x) THEN d.nhash := x ELSE d.nhash := 0 END;
  d.long := ~T.GetInt(d.ia.s^, d.ia.len, SIZE(INTEGER), x) OR (x # 0);
  d.hfrflg := d.ia.len >= 2 * SIZE(INTEGER) + d.nhash * (SIZE(LONGINT) + SIZE(INTEGER))
END OpenIndex;

(* The database dbname searched for the records holding the query's
   words, as huntmain (refer's callhunt gives it -T, -F1 and its
   buffers): the records' names in tagout, the first full records'
   text in soutput (or on standard output if NIL) *)
PROCEDURE Lookup*(o: Options; dbname-, query-: ARRAY OF CHAR; tagout, soutput: T.Buffer);
  VAR name, key, q: S.String; words: Words; nitem, nfound, pos, i: LONGINT;
    master: Hits; keys: T.Buffer;
BEGIN
  name := ToDir(dbname);
  key := S.New(dbname);
  IF (db = NIL) OR ~S.Equal(db.name^, key^) THEN
    NEW(db); db.name := key;
    q := S.Concat(name^, ".ib"); q := Path(q^);
    IF Readable(q^) THEN
      db.inverted := TRUE; OpenIndex(db, name^)
    ELSE
      db.inverted := FALSE; db.ic := T.New();
      IF ~MakeKeys(name^, db.ic) THEN
        db := NIL; Error("No files ", name^, 0AX)
      END;
      db.date := Now()
    END
  END;
  indexDate := db.date;
  (* with no tagout, the names grep finds are dropped, as hunt's
     tgbuff *)
  IF tagout # NIL THEN T.Clear(tagout) END;
  IF ~db.inverted THEN
    IF tagout # NIL THEN GrepCall(query, db.ic, tagout) END;
    RETURN
  END;
  words := NIL; pos := 0; nitem := 0;
  GetQuery(query, S.Length(query), TRUE, pos, words, nitem);
  IF words = NIL THEN NEW(words, 1) END;
  Distinct(words, nitem);
  NEW(master, 64);
  nfound := DoQuery(db, o, words, nitem, master);
  IF ~o.falseDrops THEN
    nfound := BadDrop(db, o, master, nfound, words, nitem, soutput)
  END;
  IF o.tags > 0 THEN
    IF nfound > o.tags THEN nfound := o.tags END;
    Result(db, master, nfound, tagout)
  END;
  IF nfg > 0 THEN
    q := S.New("");
    FOR i := 0 TO nitem - 1 DO q := S.Concat3(q^, " ", words[i]^) END;
    keys := T.New();
    FOR i := 0 TO nfg - 1 DO
      IF ~MakeKeys(fgnames[i]^, keys) THEN
        Error("Can't read fgrep index ", fgnames[i]^, ".ig")
      END;
      IF tagout # NIL THEN GrepCall(q^, keys, tagout) END
    END
  END
END Lookup;

(* No database, file or query kept from an earlier search, as a new
   run of hunt starts *)
PROCEDURE Reset*;
BEGIN
  usedir := S.New(""); indexDate := 0; keepOld := TRUE; db := NIL;
  NEW(hh, 50); FOR nfg := 0 TO 49 DO hh[nfg] := 0 END;
  fgnames := NIL; nfg := 0; reached := 0;
  file.path := NIL; file.text := T.New(); file.ok := FALSE
END Reset;

BEGIN
  Reset
END RefHunt.
