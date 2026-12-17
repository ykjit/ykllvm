; RUN: opt -passes='yk-module-clone,inline' -S %s | FileCheck %s
;
; Check that an address-taken function's call to its opt clone is not inlined
; (AOT). If it were, the clone's blocks would become part of a traceable
; function and BasicBlockTracer would add tracing checks to them, even though
; they only run when we're not tracing.
;
; Also check that opt clones are still inlined into other opt clones.

; CHECK-LABEL: define internal i32 @lib_fn(
; CHECK: not_tracing{{.*}}:
; CHECK-NEXT: tail call i32 @__yk_opt_lib_fn(i32 %x) #[[NOINLINE:[0-9]+]]

; CHECK-LABEL: define i32 @caller(
; CHECK: not_tracing{{.*}}:
; CHECK-NEXT: call i32 @__yk_opt_lib_fn(i32 %x) #[[NOINLINE]]

; CHECK-LABEL: define i32 @__yk_opt_caller(
; CHECK-NOT: call
; CHECK: mul i32 %x, 3
; CHECK-NOT: call
; CHECK: ret i32

; CHECK: attributes #[[NOINLINE]] = { noinline }

@table = global ptr @lib_fn

define internal i32 @lib_fn(i32 %x) {
entry:
  %c = icmp sgt i32 %x, 0
  br i1 %c, label %pos, label %neg
pos:
  %a = mul i32 %x, 3
  br label %done
neg:
  %b = sub i32 0, %x
  br label %done
done:
  %r = phi i32 [ %a, %pos ], [ %b, %neg ]
  ret i32 %r
}

define i32 @caller(i32 %x) {
  %r = call i32 @lib_fn(i32 %x)
  ret i32 %r
}
