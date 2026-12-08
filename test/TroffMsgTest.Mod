MODULE TroffMsgTest;
(* Tests of TroffMsg: the warning classes troff starts with, and
   messages with and without the hooks the input layer sets.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, M := TroffMsg;

PROCEDURE Bool(b: BOOLEAN);
BEGIN
  IF b THEN Out.String(" yes") ELSE Out.String(" no") END
END Bool;

PROCEDURE Where;
BEGIN
  RoffDiag.String("; line 3, file x.tr")
END Where;

PROCEDURE Stack;
BEGIN
  RoffDiag.Start; RoffDiag.String("xx yy "); RoffDiag.Ln; RoffDiag.End
END Stack;

BEGIN
  RoffDiag.SetName("troff");
  (* ni.c: warn = WARN_FONT *)
  Out.String("font"); Bool(M.Warns(M.WarnFont));
  Out.String(" mac"); Bool(M.Warns(M.WarnMac));
  Out.String(" font|mac"); Bool(M.Warns(M.WarnFont + M.WarnMac)); Out.Ln;
  M.warn := M.WarnAll;
  Out.String("all: di"); Bool(M.Warns(M.WarnDi));
  Out.String(" reg"); Bool(M.Warns(M.WarnReg));
  Out.String(" mac"); Bool(M.Warns(M.WarnMac));
  Out.String(" el"); Bool(M.Warns(M.WarnEl));
  Out.String(" space"); Bool(M.Warns(M.WarnSpace)); Out.Ln;
  M.warn := M.WarnW;
  Out.String("w: di"); Bool(M.Warns(M.WarnDi)); Out.Ln;
  M.Error("plain");
  M.where := Where;
  M.Begin; RoffDiag.String("ab"); RoffDiag.Char(":"); RoffDiag.Int(-7);
  M.End;
  M.stack := Stack;
  M.Error("in a macro")
END TroffMsgTest.
