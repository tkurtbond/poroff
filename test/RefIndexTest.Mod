MODULE RefIndexTest;
(* Tests of RefKeys and RefInv against the reference's mkey and inv
   (Phase 13.1, chunk 1): the runs of test/refer/keys on upstream's
   refer/Rv7man and refer/Rbstjissue (refer/papers), each "== line",
   then mkey's keys, or inv -v's counts and the index's .ic and (with
   -d) .id, as tools/mkrefindex writes what the reference writes. The
   index's .ia and .ib are in the machine's format (PLAN.md, Phase
   13.1, #5a): RefSearchTest searches them.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT S := RoffStrings, T := RefText, RefKeys, RefInv, RoffOut, RoffDiag;

CONST
  Top = "../../test/refer/";

VAR
  rv7man, rbstjissue: T.Buffer;

PROCEDURE Read(name-: ARRAY OF CHAR; b: T.Buffer);
  VAR p: S.String;
BEGIN
  p := S.Concat(Top, name);
  IF ~T.ReadFile(p^, b) THEN
    RoffDiag.Start; RoffDiag.String("RefIndexTest: can't read ");
    RoffDiag.String(p^); RoffDiag.Ln; RoffDiag.End; RoffDiag.Exit(1)
  END
END Read;

(* The keys of both databases, as mkey with o's options *)
PROCEDURE Keys(VAR o: RefKeys.Options; keys: T.Buffer);
BEGIN
  T.Clear(keys);
  RefKeys.File(o, rv7man.s^, rv7man.len, "Rv7man", keys);
  RefKeys.File(o, rbstjissue.s^, rbstjissue.len, "Rbstjissue", keys)
END Keys;

(* The word of line at i, after blanks, i after it; "" if none *)
PROCEDURE Word(line-: ARRAY OF CHAR; VAR i: LONGINT): S.String;
  VAR start: LONGINT;
BEGIN
  WHILE line[i] = " " DO INC(i) END;
  start := i;
  WHILE (line[i] # " ") & (line[i] # 0X) DO INC(i) END;
  RETURN S.Sub(line, start, i - start)
END Word;

PROCEDURE Run(line-: ARRAY OF CHAR);
  VAR o: RefKeys.Options; i: LONGINT; tool, w, common: S.String;
    count, nhash: INTEGER; keep: BOOLEAN; keys: T.Buffer; x: RefInv.Index;
BEGIN
  RoffOut.String("== "); RoffOut.String(line); RoffOut.Ln;
  i := 0; tool := Word(line, i);
  RefKeys.Defaults(o); common := NIL; count := 100; nhash := 256; keep := FALSE;
  LOOP
    w := Word(line, i);
    IF w[0] = 0X THEN EXIT END;
    CASE w[1] OF
    | "c": w := Word(line, i); common := S.Concat(Top, w^)
    | "n": count := S.Atoi(w^, 2)
    | "k": o.keyCount := S.Atoi(w^, 2)
    | "l":
        o.minLen := S.Atoi(w^, 2);
        IF o.minLen <= 0 THEN o.minLen := 3 END
    | "s": o.labels := FALSE
    | "w": o.wholeFile := TRUE
    | "i": o.ignore := Word(line, i)
    | "h": nhash := S.Atoi(w^, 2)
    | "d": keep := TRUE
    END
  END;
  RefKeys.SetCommon(common, count);
  keys := T.New();
  IF tool[0] = "m" THEN
    Keys(o, keys); RoffOut.Bytes(keys.s^, keys.len)
  ELSE
    RefKeys.Defaults(o); Keys(o, keys);
    RefInv.Make(keys.s^, keys.len, nhash, keep, 0, x);
    RoffOut.Int(x.keys); RoffOut.String(" key occurrences,  ");
    RoffOut.Int(x.hashes); RoffOut.String(" hashes, ");
    RoffOut.Int(x.docs); RoffOut.String(" docs"); RoffOut.Ln;
    RoffOut.String("-- ic"); RoffOut.Ln; RoffOut.Bytes(x.ic.s^, x.ic.len);
    IF keep THEN
      RoffOut.String("-- id"); RoffOut.Ln; RoffOut.Bytes(x.id.s^, x.id.len)
    END
  END
END Run;

PROCEDURE Main;
  VAR b: T.Buffer; i, j: LONGINT; line: S.String;
BEGIN
  rv7man := T.New(); Read("Rv7man", rv7man);
  rbstjissue := T.New(); Read("Rbstjissue", rbstjissue);
  b := T.New(); Read("keys", b);
  i := 0;
  WHILE i < b.len DO
    j := i; WHILE b.s[j] # 0AX DO INC(j) END;
    IF b.s[i] # "#" THEN line := S.Sub(b.s^, i, j - i); Run(line^) END;
    i := j + 1
  END;
  RoffOut.Flush
END Main;

BEGIN
  Main
END RefIndexTest.
