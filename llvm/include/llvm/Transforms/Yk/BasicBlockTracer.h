#ifndef LLVM_TRANSFORMS_YK_BASIC_BLOCK_TRACER_H
#define LLVM_TRANSFORMS_YK_BASIC_BLOCK_TRACER_H

#include "llvm/Pass.h"

// The name of the trace function - used in swt tracing.
#define YK_TRACE_FUNCTION "__yk_trace_basicblock"

// The name of the trace buffer thread local: its ABI must be
// `{ u32 *cursor; u32 *end; }`.
#define YK_TRACE_BUFFER_TL "__yk_trace_buffer"

// The name of the dummy (noop) trace function - used in multi-module swt
// tracing.
#define YK_TRACE_FUNCTION_DUMMY "__yk_trace_basicblock_dummy"

namespace llvm {

class BranchInst;
class GlobalVariable;
class Module;

ModulePass *createYkBasicBlockTracerPass();

/// Returns true if `Branch` depends on the outcome of a `yk_is_interpreting`
/// check in the instruction before the `Branch`.
bool branchesOnPrecedingYkIsInterpreting(const BranchInst &Branch);

/// Get or create the __yk_thread_tracing_state thread-local variable.
/// This TLS variable is shared between ConditionalPromoteCalls and
/// BasicBlockTracer passes to check whether tracing is active.
GlobalVariable *getOrCreateThreadTracingState(Module &M);

} // namespace llvm

#endif
