; RUN: llc -stop-after yk-basicblock-tracer-pass -yk-insert-stackmaps -yk-basicblock-tracer < %s | FileCheck %s
; RUN: llc -mtriple=x86_64-unknown-linux-gnu -yk-embed-ir -yk-insert-stackmaps -yk-basicblock-tracer < %s | FileCheck %s --check-prefix=YKIR

declare i1 @yk_is_interpreting()
declare void @unknown()

define void @dispatch() noinline optnone {
; YKIR-LABEL: ykllvm.yk_ir.start:
; YKIR: .byte 5{{$}}
; YKIR-NEXT: .quad 2{{$}}
; CHECK-LABEL: define void @dispatch
; CHECK: %mode = call i1 @yk_is_interpreting()
; CHECK-NEXT: br i1 %mode
; CHECK: interp:
; CHECK-NOT: @__yk_trace_basicblock
; CHECK: br label %done
; CHECK: tracing:
; CHECK: call preserve_allcc void @__yk_trace_basicblock
  %mode = call i1 @yk_is_interpreting()
  br i1 %mode, label %interp, label %tracing
interp:
  br label %done
tracing:
; CHECK: call void @unknown()
; CHECK: call void {{.*}}@llvm.experimental.stackmap
; CHECK-NEXT: br i1 %saved
  %saved = call i1 @yk_is_interpreting()
  call void @unknown()
  br i1 %saved, label %done, label %other
other:
  ret void
done:
  ret void
}
