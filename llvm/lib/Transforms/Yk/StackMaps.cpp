//===- StackMaps.cpp - Pass to add Stackmaps for JIT deoptimisation --===//
//
// Add stackmap calls to the AOT-compiled module at each point that there could
// be a guard failure once traced and JITted. The information collected by
// those calls allows us to recreate the stack after a guard failure and return
// straight back to the AOT-compiled interpreter without the need for a
// stop-gap interpreter.

#include "llvm/Transforms/Yk/Stackmaps.h"
#include "llvm/IR/BasicBlock.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/Module.h"
#include "llvm/IR/Verifier.h"
#include "llvm/InitializePasses.h"
#include "llvm/Pass.h"
#include "llvm/Transforms/Yk/BasicBlockTracer.h"
#include "llvm/Transforms/Yk/ConditionalPromoteCalls.h"
#include "llvm/Transforms/Yk/ControlPoint.h"
#include "llvm/Transforms/Yk/LivenessAnalysis.h"
#include "llvm/YkIR/YkIRWriter.h"

#define DEBUG_TYPE "yk-stackmaps"

using namespace llvm;

namespace llvm {
void initializeYkStackmapsPass(PassRegistry &);
} // namespace llvm

namespace {

class YkStackmaps : public ModulePass {
private:
  uint64_t StackmapIDStart;

public:
  static char ID;
  YkStackmaps(uint64_t stackmapIDStart = 1)
      : ModulePass(ID), StackmapIDStart(stackmapIDStart) {
    initializeYkStackmapsPass(*PassRegistry::getPassRegistry());
  }

  bool runOnModule(Module &M) override {
    LLVMContext &Context = M.getContext();

    const Intrinsic::ID SMFuncID =
        Intrinsic::lookupIntrinsicID("llvm.experimental.stackmap");
    if (SMFuncID == Intrinsic::not_intrinsic) {
      Context.emitError("can't find stackmap()");
      return false;
    }

    struct SM {
      Instruction *inst;
      std::vector<Value *> live_vars;
    };
    std::vector<SM> SMCalls;
    for (Function &F : M) {
      if (F.empty()) // skip declarations.
        continue;
      // Skip untraceable functions.
      if (F.hasFnAttribute(YK_OUTLINE_FNATTR) && !(containsControlPoint(F))) {
        continue;
      }

      LivenessAnalysis LA(&F);
      for (BasicBlock &BB : F) {
        if (hasPromotePurpose(&BB.front(), YK_PROMOTE_CHECK_BB)) {
          // Promotions are preceded by an "are we tracing?" check. If these
          // fail, we don't deopt: we jump to another block. We thus don't need
          // a stackmap for these.
          continue;
        }

        for (Instruction &I : BB) {
          if (isa<CallInst>(I)) {
            CallInst &CI = cast<CallInst>(I);
            if (CI.isInlineAsm())
              continue;
            // We don't need to insert stackmaps after intrinsics. But since we
            // can't tell if an indirect call is an intrinsic at compile time,
            // emit a stackmap in those cases too.

            Function *CF = nullptr;
            if (!CI.isIndirectCall()) {
              if (auto *alias = dyn_cast<GlobalAlias>(CI.getCalledOperand())) {
                CF = dyn_cast<Function>(alias->getAliaseeObject());
              } else {
                CF = dyn_cast<Function>(
                    CI.getCalledOperand()->stripPointerCasts());
              }
              assert(CF && "Could not retrieve called function.");

              if (CF->isIntrinsic()) {
                // This also skips the control point which is called via a
                // patchpoint intrinsic, which already emits a stackmap.
                continue;
              }

              if (CF->isDeclaration() &&
                  !CF->getName().starts_with("__yk_promote")) {
                continue;
              }
            }
            if (CF && CF->getName().starts_with("__yk_promote")) {
              // If it's a call to yk_promote* then the return value of the
              // promotion needs to be tracked too. This is because the trace
              // builder will recognise calls to yk_promote specially and
              // replace them with a guard that deopts to immediately after the
              // call (at which point the return value is live and needs to be
              // materialised for correctness).
              SMCalls.push_back(
                  {I.getNextNode(), LA.getLiveVarsBefore(I.getNextNode())});
            } else {
              // YKFIXME: As a horrible hack to make stackmaps more like
              // patchpoints, we add a final element to function call stackmaps
              // that captures that call's return value if (a) the function can
              // return a value (b) that value is used after this call. If
              // either of those two things is not true, we duplicate the last
              // existing value of the stackmap (if such a value exists). This
              // behaviour is relied on by yk's aot_ir to create two statepoints
              // from this single stackmap.
              // A suspended caller resumes after the call, so operands whose
              // last use is the call do not need a location in its frame.
              auto Live = LA.getLiveVarsBefore(I.getNextNode());
              auto Ret = std::find(Live.begin(), Live.end(), &CI);
              if (Ret != Live.end())
                std::rotate(Ret, Ret + 1, Live.end());
              else if (!Live.empty())
                Live.push_back(Live.back());
              SMCalls.push_back({I.getNextNode(), std::move(Live)});
            }
          } else if ((isa<BranchInst>(I) &&
                      cast<BranchInst>(I).isConditional() &&
                      !branchesOnPrecedingYkIsInterpreting(
                          cast<BranchInst>(I))) ||
                     isa<SwitchInst>(I)) {
            SMCalls.push_back({&I, LA.getLiveVarsBefore(&I)});
          }
        }
      }
    }

    Function *SMFunc = Intrinsic::getOrInsertDeclaration(&M, SMFuncID);
    assert(SMFunc != nullptr);

    uint64_t Count = StackmapIDStart;
    Value *Shadow = ConstantInt::get(Type::getInt32Ty(Context), 0);
    for (SM P : SMCalls) {
      IRBuilder<> Bldr(P.inst);
      Value *SMID = ConstantInt::get(Type::getInt64Ty(Context), Count);
      std::vector<Value *> Args = {SMID, Shadow};
      for (Value *A : P.live_vars)
        Args.push_back(A);

      Bldr.CreateCall(SMFunc->getFunctionType(), SMFunc,
                      ArrayRef<Value *>(Args));
      Count++;
    }

#ifndef NDEBUG
    // Our pass runs after LLVM normally does its verify pass. In debug builds
    // we run it again to check that our pass is generating valid IR.
    if (verifyModule(M, &errs())) {
      Context.emitError("Stackmap insertion pass generated invalid IR!");
      return false;
    }
#endif
    return true;
  }
};
} // namespace

char YkStackmaps::ID = 0;
INITIALIZE_PASS(YkStackmaps, DEBUG_TYPE, "yk stackmaps", false, false)

/**
 * @brief Creates a new YkStackmaps pass.
 *
 * @param stackmapIDStart The first stackmap ID available for use by this pass.
 *                        Defaults to 1 if not specified.
 * @return ModulePass* A pointer to the newly created YkStackmaps pass.
 */
ModulePass *llvm::createYkStackmapsPass(uint64_t stackmapIDStart = 1) {
  return new YkStackmaps(stackmapIDStart);
}
