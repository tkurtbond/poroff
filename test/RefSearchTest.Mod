MODULE RefSearchTest;
(* Tests of RefHunt, with RefKeys, RefInv and RefFgrep, against the
   reference's hunt (Phase 13.1, chunk 1): the searches of
   test/refer/searches, each "== line" and what it writes, as
   tools/mkrefsearch writes what hunt writes. The index refer/Ind of
   upstream's refer/Rv7man and refer/Rbstjissue (refer/papers) is made
   here, in build/test, by RefKeys and RefInv with mkey's defaults and
   997 hashes, as upstream's runinv.sh makes it; RefSearch.bib is a
   copy of Rbstjissue, searched with no index. Each search is run as
   hunt runs it, with -F and -T, -a and -C, its records written whole
   to standard output and its names (with an index) after them; with
   -P, the names grep finds are read by RefHunt.FindLine and written
   whole, as hunt -Fy writes them for a plain file.

   Then the searches of test/refer/differs, where poroff differs from
   hunt by the user's choices (PLAN.md, Phase 13.1, chunk 1), their
   output checked by hand (test/refer/differs.out, which mkrefsearch
   puts after hunt's). Their database may be two, a,b, searched one
   after the other with nothing reset between, as refer searches its
   -p databases; other/Ind is the index of other/Rbstjissue alone.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT S := RoffStrings, T := RefText, RefKeys, RefInv, RefHunt, RoffOut,
  RoffDiag, UnixFiles, UnixErrors;

CONST
  Top = "../../test/refer/";

VAR
  err: UnixErrors.Error;

PROCEDURE Fail(msg-, arg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String("RefSearchTest: "); RoffDiag.String(msg);
  RoffDiag.String(arg); RoffDiag.Ln; RoffDiag.End; RoffDiag.Exit(1)
END Fail;

PROCEDURE Read(path-: ARRAY OF CHAR; b: T.Buffer);
BEGIN
  IF ~T.ReadFile(path, b) THEN Fail("can't read ", path) END
END Read;

PROCEDURE Write(path-: ARRAY OF CHAR; b: T.Buffer);
  VAR fd, pos, n: LONGINT; p: S.String;
BEGIN
  p := S.New(path);
  IF ~UnixFiles.OpenWrite(p^, {UnixFiles.create, UnixFiles.truncate}, 1A4H, fd, err) THEN
    Fail("can't write ", path)
  END;
  pos := 0;
  WHILE (pos < b.len) & UnixFiles.Write(fd, b.s^, pos, b.len - pos, n, err) DO
    INC(pos, n)
  END;
  IF pos < b.len THEN Fail("can't write ", path) END;
  UnixFiles.Close(fd)
END Write;

(* refer/Ind and its databases, and RefSearch.bib *)
PROCEDURE Setup;
  VAR text, keys: T.Buffer; o: RefKeys.Options; x: RefInv.Index; a: S.String;

  PROCEDURE Database(name-: ARRAY OF CHAR);
    VAR p: S.String;
  BEGIN
    p := S.Concat(Top, name); Read(p^, text);
    p := S.Concat("refer/", name); Write(p^, text);
    RefKeys.File(o, text.s^, text.len, name, keys)
  END Database;

BEGIN
  IF ~UnixFiles.MakeDirectory("refer", 1EDH, err) & (err.code # UnixErrors.EEXIST) THEN
    Fail("can't make ", "refer")
  END;
  text := T.New(); keys := T.New(); RefKeys.Defaults(o);
  Database("Rv7man"); Database("Rbstjissue");
  RefInv.Make(keys.s^, keys.len, 997, FALSE, 0, x);
  Write("refer/Ind.ia", x.ia); Write("refer/Ind.ib", x.ib); Write("refer/Ind.ic", x.ic);
  IF ~UnixFiles.MakeDirectory("other", 1EDH, err) & (err.code # UnixErrors.EEXIST) THEN
    Fail("can't make ", "other")
  END;
  T.Clear(keys); a := S.Concat(Top, "Rbstjissue"); Read(a^, text);
  Write("other/Rbstjissue", text);
  RefKeys.File(o, text.s^, text.len, "Rbstjissue", keys);
  RefInv.Make(keys.s^, keys.len, 997, FALSE, 0, x);
  Write("other/Ind.ia", x.ia); Write("other/Ind.ib", x.ib); Write("other/Ind.ic", x.ic);
  a := S.Concat(Top, "Rbstjissue"); Read(a^, text); Write("RefSearch.bib", text)
END Setup;

(* The search opts|db|query, as hunt runs it *)
PROCEDURE Search(line-: ARRAY OF CHAR);
  VAR o: RefHunt.Options; plain: BOOLEAN; i, j, k, len: LONGINT;
    opts, db, query, a: S.String; tags, out: T.Buffer;
BEGIN
  i := 0; WHILE line[i] # "|" DO INC(i) END;
  opts := S.Sub(line, 0, i);
  j := i + 1; WHILE line[j] # "|" DO INC(j) END;
  db := S.Sub(line, i + 1, j - i - 1);
  query := S.Sub(line, j + 1, S.Length(line) - j - 1);
  RefHunt.Defaults(o); plain := FALSE; i := 0;
  WHILE opts[i] # 0X DO
    IF opts[i] = "-" THEN
      CASE opts[i + 1] OF
      | "F": o.full := RefHunt.SetFrom(opts[i + 2])
      | "T": o.tags := RefHunt.SetFrom(opts[i + 2])
      | "a": o.falseDrops := TRUE
      | "C": o.colevel := S.Atoi(opts^, i + 2)
      | "P": plain := TRUE
      END
    END;
    INC(i)
  END;
  RoffOut.String("== "); RoffOut.String(line); RoffOut.Ln;
  RefHunt.Reset;
  i := 0; WHILE (db[i] # 0X) & (db[i] # ",") DO INC(i) END;
  IF db[i] = "," THEN
    a := S.Sub(db^, 0, i); RoffOut.String("-- "); RoffOut.String(a^); RoffOut.Ln;
    RefHunt.Lookup(o, a^, query^, NIL, NIL);
    db := S.Sub(db^, i + 1, S.Length(db^) - i - 1);
    RoffOut.String("-- "); RoffOut.String(db^); RoffOut.Ln
  END;
  IF plain THEN
    tags := T.New(); out := T.New();
    RefHunt.Lookup(o, db^, query^, tags, NIL);
    j := 0;
    WHILE j < tags.len DO
      k := j; WHILE tags.s[k] # 0AX DO INC(k) END;
      a := S.Sub(tags.s^, j, k - j);
      len := RefHunt.FindLine(a^, 1000, 0, out);
      IF len > 0 THEN RoffOut.String(out.s^) END;
      j := k + 1
    END
  ELSE RefHunt.Lookup(o, db^, query^, NIL, NIL)
  END
END Search;

(* The searches in the file name of test/refer *)
PROCEDURE Searches(name-: ARRAY OF CHAR);
  VAR b: T.Buffer; i, j: LONGINT; line: S.String;
BEGIN
  b := T.New(); line := S.Concat(Top, name); Read(line^, b);
  i := 0;
  WHILE i < b.len DO
    j := i; WHILE b.s[j] # 0AX DO INC(j) END;
    IF b.s[i] # "#" THEN line := S.Sub(b.s^, i, j - i); Search(line^) END;
    i := j + 1
  END
END Searches;

PROCEDURE Main;
BEGIN
  Setup; Searches("searches"); Searches("differs");
  RoffOut.Flush
END Main;

BEGIN
  Main
END RefSearchTest.
