; Ada83 Compiler Output
; A check's raise arm is the exceptional one (RM 11.1); a null loop
; range (RM 5.5), a polled select (RM 9.7.1) and a pending abort
; (RM 9.10) are merely lopsided. These are the only weights the front
; end claims to know.
!0 = !{!"branch_weights", i32 1, i32 2000}
!1 = !{!"branch_weights", i32 2000, i32 1}
!5 = !{!"branch_weights", i32 1, i32 10}
!6 = !{!"branch_weights", i32 10, i32 1}
declare i32 @memcmp (ptr, ptr, i64)
declare void @exit (i32)
declare ptr @malloc (i64)
declare void @free (ptr)
declare i32 @printf (ptr, ...)
declare i64 @strlen (ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare i64 @syscall (i64, ...)
declare i64 @sysconf (i32)
declare i32 @getrlimit (i32, ptr)
declare i32 @clock_gettime (i32, ptr)
declare i32 @pthread_join (ptr, ptr)
declare i32 @pthread_mutex_lock (ptr)
declare i32 @pthread_mutex_trylock (ptr)
declare i32 @pthread_mutex_unlock (ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.stackrestore.p0 (ptr)
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare double @llvm.round.f64 (double)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64 (i64, i64)
; Runtime globals; no thread-local here is general-dynamic, so none
; of them costs a __tls_get_addr call
@__all_tasks = linkonce_odr global ptr null
; online cores as __ada_tasking_init found them, 0 where the host
; does not say; spun task threads, raised once a thread is running
; and lowered by whichever join claims its identifier.  Both are
; advice to __ada_spin_budget and nothing reads them for a decision
; that has to be right, so a stale read only mistunes one spin.
@__ada_spin_cores = linkonce_odr global i32 0
@__ada_task_threads = linkonce_odr global i32 0
; per-task: current exception, master chain, own control block
@__current_exception = linkonce_odr thread_local(initialexec) global ptr null
; a check that knows why it failed leaves its wording in the pending
; slot; every raise drains that slot into the reported one, so a raise
; from anywhere else clears it rather than inheriting it
@__pending_detail = linkonce_odr thread_local(initialexec) global ptr null
@__reported_detail = linkonce_odr thread_local(initialexec) global ptr null
; a Finalize that propagated leaves its mark here; the finalization
; that invoked it carries on, and turns the mark into PROGRAM_ERROR
; once every object it owes has been finalized
@__finalize_failed = linkonce_odr thread_local(initialexec) global i8 0
@__master_chain = linkonce_odr thread_local(initialexec) global ptr null
; retired master records, reusable by this thread; enter and release
; both run on the owning task's thread, so no lock guards this list
@__master_free = linkonce_odr thread_local(initialexec) global ptr null
; retired task control blocks, reusable by this thread; created and
; reclaimed by the master's owner, so no lock guards this list either
@__tcb_free = linkonce_odr thread_local(initialexec) global ptr null
@__self_task = linkonce_odr thread_local(initialexec) global ptr null
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
define linkonce_odr void @__ada_rt_thread_join(ptr %tid) {
  %_j = call i32 @pthread_join(ptr %tid, ptr null)
  ret void
}
define linkonce_odr i64 @__ada_rt_now_us() nounwind willreturn {
  %ts = alloca [16 x i8], align 8
  %_r = call i32 @clock_gettime(i32 0, ptr %ts)
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  %sec = load i64, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  %ns = load i64, ptr %nsp
  %s_us = mul i64 %sec, 1000000
  %ns_us = sdiv i64 %ns, 1000
  %us = add i64 %s_us, %ns_us
  ret i64 %us
}
; RM 13.2: what a collection no length clause bounds may hold -- a
; sixty-fourth of the memory the machine says it has, so sixty-four
; such collections fit it, or 256 MiB where the machine will not say
define linkonce_odr i64 @__ada_collection_default_bytes() nounwind noinline cold {
entry:
  %pages = call i64 @sysconf(i32 85)  ; _SC_PHYS_PAGES
  %page = call i64 @sysconf(i32 30)  ; _SC_PAGESIZE
  %counted = icmp sgt i64 %pages, 0
  %sized = icmp sgt i64 %page, 0
  %told = and i1 %counted, %sized
  %product = mul i64 %pages, %page
  %total = select i1 %told, i64 %product, i64 0
  %known = icmp sgt i64 %total, 0
  %share = sdiv i64 %total, 64
  %default = select i1 %known, i64 %share, i64 268435456
  ret i64 %default
}
; Standard exception identities
@__exc.constraint_error = linkonce_odr constant [17 x i8] c"CONSTRAINT_ERROR\00"
@__exc.program_error    = linkonce_odr constant [14 x i8] c"PROGRAM_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
@__exc.tasking_error    = linkonce_odr constant [14 x i8] c"TASKING_ERROR\00"
@__exc.abort            = linkonce_odr constant [6 x i8] c"ABORT\00"

; ---- What a collection may hold (RM 11.1, RM 13.2) ----
; the reservation is what the collection may hold: what its length
; clause states, or the machine's default, settled on the first ask.
; A stated -1 less what is taken is a number no collection reaches
define linkonce_odr i64 @__ada_collection_spare(ptr %pool) nounwind {
entry:
  %reservation = getelementptr inbounds i8, ptr %pool, i64 560
  %stated = load i64, ptr %reservation
  %unset = icmp eq i64 %stated, 0
  br i1 %unset, label %settle, label %measure
settle:
  %default = call i64 @__ada_collection_default_bytes()
  store i64 %default, ptr %reservation
  br label %measure
measure:
  %bound = phi i64 [ %stated, %entry ], [ %default, %settle ]
  %held = getelementptr inbounds i8, ptr %pool, i64 552
  %taken = load i64, ptr %held
  %spare = sub i64 %bound, %taken
  ret i64 %spare
}

define linkonce_odr void @__ada_collection_adjust(ptr %pool, i64 %delta) nounwind {
entry:
  %held = getelementptr inbounds i8, ptr %pool, i64 552
  %taken = load i64, ptr %held
  %after = add i64 %taken, %delta
  store i64 %after, ptr %held
  ret void
}

; A collection a pool cannot serve -- an unconstrained array, a
; discriminated record, an object above the block cutoff -- is one
; malloc per object, so it is counted per object too: beside a malloc
; the count is free, and the reservation is the one a pool grows
; against, so the two routes cannot disagree about the collection.
define linkonce_odr noalias ptr @__ada_collection_allocate(ptr %pool, i64 %size) uwtable {
entry:
  %lock.take = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.take = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.take = icmp ne i8 %shared.take, 0
  br i1 %guarded.take, label %spin.take, label %held.take
spin.take:
  %was.take = atomicrmw xchg ptr %lock.take, i32 1 acquire, align 4
  %busy.take = icmp ne i32 %was.take, 0
  br i1 %busy.take, label %spin.take, label %held.take
held.take:
  %spare = call i64 @__ada_collection_spare(ptr %pool)
  %over = icmp ugt i64 %size, %spare
  br i1 %over, label %refuse, label %charge
charge:
  call void @__ada_collection_adjust(ptr %pool, i64 %size)
  br i1 %guarded.take, label %unlock.charge, label %obtain
unlock.charge:
  store atomic i32 0, ptr %lock.take release, align 4
  br label %obtain
obtain:
  %p = call ptr @malloc (i64 %size)
  %isnull = icmp eq ptr %p, null
  br i1 %isnull, label %refund, label %ok
ok:
  ret ptr %p
refuse:
  br i1 %guarded.take, label %unlock.refuse, label %refused
unlock.refuse:
  store atomic i32 0, ptr %lock.take release, align 4
  br label %refused
refused:
  br label %raise
refund:
  %back = sub i64 0, %size
  %lock.give = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.give = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.give = icmp ne i8 %shared.give, 0
  br i1 %guarded.give, label %spin.give, label %held.give
spin.give:
  %was.give = atomicrmw xchg ptr %lock.give, i32 1 acquire, align 4
  %busy.give = icmp ne i32 %was.give, 0
  br i1 %busy.give, label %spin.give, label %held.give
held.give:
  call void @__ada_collection_adjust(ptr %pool, i64 %back)
  br i1 %guarded.give, label %unlock.give, label %raise
unlock.give:
  store atomic i32 0, ptr %lock.give release, align 4
  br label %raise
raise:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

define linkonce_odr void @__ada_collection_free(ptr %pool, ptr %p, i64 %size) nounwind {
entry:
  %absent = icmp eq ptr %p, null
  br i1 %absent, label %done, label %credit
credit:
  %back = sub i64 0, %size
  %lock.put = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.put = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.put = icmp ne i8 %shared.put, 0
  br i1 %guarded.put, label %spin.put, label %held.put
spin.put:
  %was.put = atomicrmw xchg ptr %lock.put, i32 1 acquire, align 4
  %busy.put = icmp ne i32 %was.put, 0
  br i1 %busy.put, label %spin.put, label %held.put
held.put:
  call void @__ada_collection_adjust(ptr %pool, i64 %back)
  br i1 %guarded.put, label %unlock.put, label %hand
unlock.put:
  store atomic i32 0, ptr %lock.put release, align 4
  br label %hand
hand:
  call void @free (ptr %p)
  br label %done
done:
  ret void
}

; ---- Collection pools (RM 4.8): size classes, a chain of chunks ----
@__ada_tasks_started = linkonce_odr global i8 0
; every byte a pool holds stays reachable from the chunk chain, so a
; pool that grows is a pool that is being used, never one that leaks --
; and the chunk is the only granularity the collection is counted at,
; which is why the count can afford to ask the machine how large it is
define linkonce_odr ptr @__ada_pool_extend(ptr %pool, i64 %block) nounwind {
entry:
  %least = add i64 %block, 16
  %spare = call i64 @__ada_collection_spare(ptr %pool)
  %short = icmp ult i64 %spare, %least
  br i1 %short, label %none, label %room
room:
  %plan = getelementptr inbounds i8, ptr %pool, i64 536
  %planned = load i64, ptr %plan
  %fresh = icmp eq i64 %planned, 0
  %seeded = select i1 %fresh, i64 4096, i64 %planned
  %over = icmp ugt i64 %seeded, 1048576
  %capped = select i1 %over, i64 1048576, i64 %seeded
  %tight = icmp ult i64 %capped, %least
  %sized = select i1 %tight, i64 %least, i64 %capped
  %greedy = icmp ugt i64 %sized, %spare
  %wanted = select i1 %greedy, i64 %spare, i64 %sized
  %chunk = call ptr @malloc (i64 %wanted)
  %refused = icmp eq ptr %chunk, null
  br i1 %refused, label %retry, label %adopt
retry:
  %minimal = call ptr @malloc (i64 %least)
  %exhausted = icmp eq ptr %minimal, null
  br i1 %exhausted, label %none, label %adopt
none:
  ret ptr null
adopt:
  %taken = phi ptr [ %chunk, %room ], [ %minimal, %retry ]
  %span = phi i64 [ %wanted, %room ], [ %least, %retry ]
  call void @__ada_collection_adjust(ptr %pool, i64 %span)
  %chain = getelementptr inbounds i8, ptr %pool, i64 528
  %older = load ptr, ptr %chain
  store ptr %older, ptr %taken  ; chunk header: the chunk before it
  store ptr %taken, ptr %chain
  %payload = getelementptr inbounds i8, ptr %taken, i64 16
  %second = getelementptr inbounds i8, ptr %payload, i64 %block
  %bump = getelementptr inbounds i8, ptr %pool, i64 512
  store ptr %second, ptr %bump
  %limit = getelementptr inbounds i8, ptr %taken, i64 %span
  %edge = getelementptr inbounds i8, ptr %pool, i64 520
  store ptr %limit, ptr %edge
  %doubled = shl i64 %span, 1
  store i64 %doubled, ptr %plan
  ret ptr %payload
}

; The slow half, kept out of line so the fast half needs no frame: one
; more chunk, or the RM 11.1 STORAGE_ERROR for a collection that cannot
; grow.  Two tasks that arrive here together each get a chunk and the
; loser's remainder is only unused, never unreachable -- it is chained.
define linkonce_odr noalias ptr @__ada_pool_grow(ptr %pool, i64 %block) uwtable noinline cold {
entry:
  %lock.grow = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.grow = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.grow = icmp ne i8 %shared.grow, 0
  br i1 %guarded.grow, label %spin.grow, label %held.grow
spin.grow:
  %was.grow = atomicrmw xchg ptr %lock.grow, i32 1 acquire, align 4
  %busy.grow = icmp ne i32 %was.grow, 0
  br i1 %busy.grow, label %spin.grow, label %held.grow
held.grow:
  %made = call ptr @__ada_pool_extend(ptr %pool, i64 %block)
  br i1 %guarded.grow, label %unlock.grow, label %answer
unlock.grow:
  store atomic i32 0, ptr %lock.grow release, align 4
  br label %answer
answer:
  %refused = icmp eq ptr %made, null
  br i1 %refused, label %exhausted, label %done
done:
  ret ptr %made
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; A request up to the largest class takes a block of its class, from
; the free list of the class or carved from the chunk; a larger one
; is its own malloc on the pool list of large blocks, so every byte
; of the collection stays reachable from the pool that reclaims it.
; The caller gives free the size it gave here, so the class is found
; again without a header on the block.
define linkonce_odr noalias ptr @__ada_pool_allocate(ptr %pool, i64 %size) uwtable {
entry:
  %small = icmp ule i64 %size, 1024
  br i1 %small, label %classed, label %large
classed:
  %none = icmp eq i64 %size, 0
  %least = select i1 %none, i64 1, i64 %size
  %under = sub i64 %least, 1
  %class = lshr i64 %under, 4
  %list = getelementptr inbounds ptr, ptr %pool, i64 %class  ; the free list of the class
  %steps = add i64 %class, 1
  %block = shl i64 %steps, 4  ; the class block
  %lock.get = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.get = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.get = icmp ne i8 %shared.get, 0
  br i1 %guarded.get, label %spin.get, label %held.get
spin.get:
  %was.get = atomicrmw xchg ptr %lock.get, i32 1 acquire, align 4
  %busy.get = icmp ne i32 %was.get, 0
  br i1 %busy.get, label %spin.get, label %held.get
held.get:
  %head = load ptr, ptr %list
  %recycled = icmp ne ptr %head, null
  br i1 %recycled, label %reuse, label %carve
reuse:
  %behind = load ptr, ptr %head  ; the link lives in the free block
  %live = getelementptr inbounds i8, ptr %head, i64 8
  store i64 0, ptr %live  ; recycled: no longer a free block
  store ptr %behind, ptr %list
  br label %release
carve:
  %at = getelementptr inbounds i8, ptr %pool, i64 512
  %here = load ptr, ptr %at
  %end = getelementptr inbounds i8, ptr %pool, i64 520
  %stop = load ptr, ptr %end
  %past = getelementptr i8, ptr %here, i64 %block
  %room = icmp ule ptr %past, %stop
  br i1 %room, label %take, label %spent
take:
  store ptr %past, ptr %at
  br label %release
release:
  %got = phi ptr [ %head, %reuse ], [ %here, %take ]
  br i1 %guarded.get, label %unlock.get, label %done
unlock.get:
  store atomic i32 0, ptr %lock.get release, align 4
  br label %done
done:
  ret ptr %got
spent:
  br i1 %guarded.get, label %unlock.spent, label %empty
unlock.spent:
  store atomic i32 0, ptr %lock.get release, align 4
  br label %empty
empty:
  %grown = call ptr @__ada_pool_grow(ptr %pool, i64 %block)
  ret ptr %grown
large:
  %whole = call ptr @__ada_pool_allocate_large(ptr %pool, i64 %size)
  ret ptr %whole
}

define linkonce_odr noalias ptr @__ada_pool_allocate_large(ptr %pool, i64 %size) uwtable noinline {
entry:
  %whole = add i64 %size, 16
  %node = call ptr @malloc (i64 %whole)
  %refused = icmp eq ptr %node, null
  br i1 %refused, label %exhausted, label %weigh
weigh:
  %lock.link = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.link = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.link = icmp ne i8 %shared.link, 0
  br i1 %guarded.link, label %spin.link, label %held.link
spin.link:
  %was.link = atomicrmw xchg ptr %lock.link, i32 1 acquire, align 4
  %busy.link = icmp ne i32 %was.link, 0
  br i1 %busy.link, label %spin.link, label %held.link
held.link:
  %spare = call i64 @__ada_collection_spare(ptr %pool)
  %over = icmp ugt i64 %whole, %spare
  br i1 %over, label %refuse, label %charge
charge:
  call void @__ada_collection_adjust(ptr %pool, i64 %whole)
  %large = getelementptr inbounds i8, ptr %pool, i64 568
  %first = load ptr, ptr %large
  store ptr %first, ptr %node  ; the next large block
  %back = getelementptr inbounds i8, ptr %node, i64 8
  store ptr null, ptr %back  ; the one before it
  %some = icmp ne ptr %first, null
  br i1 %some, label %point, label %head
point:
  %behind = getelementptr inbounds i8, ptr %first, i64 8
  store ptr %node, ptr %behind
  br label %head
head:
  store ptr %node, ptr %large
  br i1 %guarded.link, label %unlock.link, label %linked
unlock.link:
  store atomic i32 0, ptr %lock.link release, align 4
  br label %linked
linked:
  %payload = getelementptr inbounds i8, ptr %node, i64 16
  ret ptr %payload
refuse:
  br i1 %guarded.link, label %unlock.refuse, label %refused.large
unlock.refuse:
  store atomic i32 0, ptr %lock.link release, align 4
  br label %refused.large
refused.large:
  call void @free (ptr %node)
  br label %exhausted
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

define linkonce_odr void @__ada_pool_free(ptr %pool, ptr %block, i64 %size) uwtable {
entry:
  %absent = icmp eq ptr %block, null
  br i1 %absent, label %done, label %sized
sized:
  %small = icmp ule i64 %size, 1024
  br i1 %small, label %guard, label %large
guard:
  %mark = getelementptr inbounds i8, ptr %block, i64 8
  %stale = load i64, ptr %mark
  %twice = icmp eq i64 %stale, -5933422213868888189
  br i1 %twice, label %erroneous, label %push
push:
  %none.put = icmp eq i64 %size, 0
  %least.put = select i1 %none.put, i64 1, i64 %size
  %under.put = sub i64 %least.put, 1
  %class.put = lshr i64 %under.put, 4
  %list.put = getelementptr inbounds ptr, ptr %pool, i64 %class.put  ; the free list of the class
  %steps.put = add i64 %class.put, 1
  %block.put = shl i64 %steps.put, 4  ; the class block
  %lock.put = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.put = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.put = icmp ne i8 %shared.put, 0
  br i1 %guarded.put, label %spin.put, label %held.put
spin.put:
  %was.put = atomicrmw xchg ptr %lock.put, i32 1 acquire, align 4
  %busy.put = icmp ne i32 %was.put, 0
  br i1 %busy.put, label %spin.put, label %held.put
held.put:
  %head = load ptr, ptr %list.put
  store ptr %head, ptr %block
  store i64 -5933422213868888189, ptr %mark  ; freed
  store ptr %block, ptr %list.put
  br i1 %guarded.put, label %unlock.put, label %pushed
unlock.put:
  store atomic i32 0, ptr %lock.put release, align 4
  br label %pushed
pushed:
  ret void
large:
  call void @__ada_pool_free_large(ptr %pool, ptr %block, i64 %size)
  br label %done
done:
  ret void
erroneous:
  %e = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

define linkonce_odr void @__ada_pool_free_large(ptr %pool, ptr %block, i64 %size) nounwind noinline {
entry:
  %node = getelementptr inbounds i8, ptr %block, i64 -16
  %whole = add i64 %size, 16
  %lock.cut = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.cut = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.cut = icmp ne i8 %shared.cut, 0
  br i1 %guarded.cut, label %spin.cut, label %held.cut
spin.cut:
  %was.cut = atomicrmw xchg ptr %lock.cut, i32 1 acquire, align 4
  %busy.cut = icmp ne i32 %was.cut, 0
  br i1 %busy.cut, label %spin.cut, label %held.cut
held.cut:
  %next = load ptr, ptr %node
  %back = getelementptr inbounds i8, ptr %node, i64 8
  %prev = load ptr, ptr %back
  %leading = icmp eq ptr %prev, null
  br i1 %leading, label %behead, label %bridge
behead:
  %large = getelementptr inbounds i8, ptr %pool, i64 568
  store ptr %next, ptr %large
  br label %rejoin
bridge:
  store ptr %next, ptr %prev
  br label %rejoin
rejoin:
  %trailing = icmp ne ptr %next, null
  br i1 %trailing, label %relink, label %credit
relink:
  %ahead = getelementptr inbounds i8, ptr %next, i64 8
  store ptr %prev, ptr %ahead
  br label %credit
credit:
  %refund = sub i64 0, %whole
  call void @__ada_collection_adjust(ptr %pool, i64 %refund)
  br i1 %guarded.cut, label %unlock.cut, label %cut.done
unlock.cut:
  store atomic i32 0, ptr %lock.cut release, align 4
  br label %cut.done
cut.done:
  call void @free (ptr %node)
  ret void
}

; ---- Collection chains: each node's second word is the address of
; the cell that points at it, the head's own for the first node ----
@__ada_chain_lock = linkonce_odr global i32 0
define linkonce_odr void @__ada_chain_link(ptr %head, ptr %node) nounwind {
entry:
  %shared.link = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.link = icmp ne i8 %shared.link, 0
  br i1 %guarded.link, label %spin.link, label %held.link
spin.link:
  %was.link = atomicrmw xchg ptr @__ada_chain_lock, i32 1 acquire, align 4
  %busy.link = icmp ne i32 %was.link, 0
  br i1 %busy.link, label %spin.link, label %held.link
held.link:
  %first = load ptr, ptr %head
  store ptr %first, ptr %node
  %cell = getelementptr inbounds i8, ptr %node, i64 8
  store ptr %head, ptr %cell
  %some = icmp ne ptr %first, null
  br i1 %some, label %behind, label %linked
behind:
  %first.cell = getelementptr inbounds i8, ptr %first, i64 8
  store ptr %node, ptr %first.cell
  br label %linked
linked:
  store ptr %node, ptr %head
  br i1 %guarded.link, label %unlock.link, label %done
unlock.link:
  store atomic i32 0, ptr @__ada_chain_lock release, align 4
  br label %done
done:
  ret void
}

; the newest node leaves the chain before it is finalized, so a
; Finalize that frees another node of the chain unlinks that one
; first; the node left behind points at itself, and unlinking it
; again changes nothing
define linkonce_odr ptr @__ada_chain_detach(ptr %head) nounwind {
entry:
  %shared.take = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.take = icmp ne i8 %shared.take, 0
  br i1 %guarded.take, label %spin.take, label %held.take
spin.take:
  %was.take = atomicrmw xchg ptr @__ada_chain_lock, i32 1 acquire, align 4
  %busy.take = icmp ne i32 %was.take, 0
  br i1 %busy.take, label %spin.take, label %held.take
held.take:
  %node = load ptr, ptr %head
  %some = icmp ne ptr %node, null
  br i1 %some, label %take, label %taken
take:
  %next = load ptr, ptr %node
  store ptr %next, ptr %head
  %more = icmp ne ptr %next, null
  br i1 %more, label %behind, label %alone
behind:
  %next.cell = getelementptr inbounds i8, ptr %next, i64 8
  store ptr %head, ptr %next.cell
  br label %alone
alone:
  store ptr null, ptr %node
  %cell = getelementptr inbounds i8, ptr %node, i64 8
  store ptr %node, ptr %cell
  br label %taken
taken:
  %got = phi ptr [ null, %held.take ], [ %node, %alone ]
  br i1 %guarded.take, label %unlock.take, label %done
unlock.take:
  store atomic i32 0, ptr @__ada_chain_lock release, align 4
  br label %done
done:
  ret ptr %got
}

@__stk_anchor = linkonce_odr thread_local(initialexec) global i64 0
@__stk_limit  = linkonce_odr thread_local(initialexec) global i64 0
; stack probe, slow path: establishes @__stack_floor
define linkonce_odr void @__ada_stack_check(i64 %size) uwtable noinline cold {
entry:
  %here_p = alloca i8
  %here = ptrtoint ptr %here_p to i64
  %a0 = load i64, ptr @__stk_anchor
  %fresh = icmp eq i64 %a0, 0
  br i1 %fresh, label %anchor, label %limit
anchor:
  store i64 %here, ptr @__stk_anchor
  br label %limit
limit:
  %a = phi i64 [%here, %anchor], [%a0, %entry]
  %l0 = load i64, ptr @__stk_limit
  %nolim = icmp eq i64 %l0, 0
  br i1 %nolim, label %query, label %check
query:
  %rl = alloca [2 x i64]
  %rc = call i32 @getrlimit(i32 3, ptr %rl)  ; RLIMIT_STACK
  %rc_ok = icmp eq i32 %rc, 0
  %cur = load i64, ptr %rl
  %inf = icmp eq i64 %cur, -1  ; RLIM_INFINITY
  %l1 = select i1 %inf, i64 1099511627776, i64 %cur  ; unlimited: 1 TiB
  %l2 = select i1 %rc_ok, i64 %l1, i64 8388608  ; unqueryable: 8 MiB
  store i64 %l2, ptr @__stk_limit
  br label %check
check:
  %l = phi i64 [%l2, %query], [%l0, %limit]
  %usable = sub i64 %l, 262144  ; limit less the safety margin
  %floor = sub i64 %a, %usable
  store i64 %floor, ptr @__stack_floor  ; publish for the fast half
  %reach = sub i64 %here, %size
  %room = icmp ugt i64 %reach, %floor
  br i1 %room, label %done, label %raise
done:
  ret void
raise:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; The secondary stack: one per task, four thread-local words
@__ss_first = linkonce_odr thread_local(initialexec) global ptr null
@__ss_chunk = linkonce_odr thread_local(initialexec) global ptr null
@__ss_top   = linkonce_odr thread_local(initialexec) global i64 0
@__ss_limit = linkonce_odr thread_local(initialexec) global i64 0

; chunk header: { ptr next; i64 capacity }; capacity doubles, capped
define linkonce_odr ptr @__ada_ss_chunk_new(ptr %previous, i64 %need) uwtable {
entry:
  %have_previous = icmp ne ptr %previous, null
  br i1 %have_previous, label %inherit, label %initial
inherit:
  %previous_next = load ptr, ptr %previous
  %previous_capacity_slot = getelementptr inbounds i8, ptr %previous, i64 8
  %previous_capacity = load i64, ptr %previous_capacity_slot
  %doubled = shl i64 %previous_capacity, 1
  %over_cap = icmp ugt i64 %doubled, 8388608
  %bounded = select i1 %over_cap, i64 8388608, i64 %doubled
  br label %size
initial:
  br label %size
size:
  %next = phi ptr [ null, %initial ], [ %previous_next, %inherit ]
  %wanted = phi i64 [ 16384, %initial ], [ %bounded, %inherit ]
  %tight = icmp ult i64 %wanted, %need
  %capacity = select i1 %tight, i64 %need, i64 %wanted
  %bytes = add i64 %capacity, 16
  %chunk = call ptr @malloc (i64 %bytes)
  %failed = icmp eq ptr %chunk, null
  br i1 %failed, label %raise, label %fill
fill:
  store ptr %next, ptr %chunk
  %capacity_slot = getelementptr inbounds i8, ptr %chunk, i64 8
  store i64 %capacity, ptr %capacity_slot
  br i1 %have_previous, label %link, label %head
link:
  store ptr %chunk, ptr %previous
  br label %done
head:
  store ptr %chunk, ptr @__ss_first
  br label %done
done:
  ret ptr %chunk
raise:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; cold path: scan chunks for one large enough, else allocate
define linkonce_odr ptr @__ada_ss_extend(i64 %need) noinline uwtable {
entry:
  %current = load ptr, ptr @__ss_chunk
  %stack_is_empty = icmp eq ptr %current, null
  br i1 %stack_is_empty, label %from_head, label %from_current
from_head:
  %head = load ptr, ptr @__ss_first
  br label %scan
from_current:
  %after_current = load ptr, ptr %current
  br label %scan
scan:
  %cursor = phi ptr [ %head, %from_head ], [ %after_current, %from_current ], [ %after_cursor, %too_small ]
  %tail = phi ptr [ null, %from_head ], [ %current, %from_current ], [ %cursor, %too_small ]
  %exhausted = icmp eq ptr %cursor, null
  br i1 %exhausted, label %create, label %measure
measure:
  %cursor_capacity_slot = getelementptr inbounds i8, ptr %cursor, i64 8
  %cursor_capacity = load i64, ptr %cursor_capacity_slot
  %roomy = icmp uge i64 %cursor_capacity, %need
  br i1 %roomy, label %adopt, label %too_small
too_small:
  %after_cursor = load ptr, ptr %cursor
  br label %scan
create:
  %made = call ptr @__ada_ss_chunk_new(ptr %tail, i64 %need)
  br label %adopt
adopt:
  %target = phi ptr [ %cursor, %measure ], [ %made, %create ]
  store ptr %target, ptr @__ss_chunk
  %target_capacity_slot = getelementptr inbounds i8, ptr %target, i64 8
  %target_capacity = load i64, ptr %target_capacity_slot
  %target_payload = getelementptr inbounds i8, ptr %target, i64 16
  %target_base = ptrtoint ptr %target_payload to i64
  %target_limit = add i64 %target_base, %target_capacity
  store i64 %target_limit, ptr @__ss_limit
  %end = add i64 %target_base, %need
  store i64 %end, ptr @__ss_top
  ret ptr %target_payload
}

; fast path allocation; a zero-byte request still gets one cell
define linkonce_odr ptr @__ada_sec_stack_alloc(i64 %size) uwtable {
entry:
  %padded = add i64 %size, 7
  %rounded = and i64 %padded, -8
  %is_empty_request = icmp eq i64 %rounded, 0
  %need = select i1 %is_empty_request, i64 8, i64 %rounded
  %top = load i64, ptr @__ss_top
  %end = add i64 %top, %need
  %limit = load i64, ptr @__ss_limit
  %fits = icmp ule i64 %end, %limit
  br i1 %fits, label %take, label %grow
take:
  store i64 %end, ptr @__ss_top
  %at = inttoptr i64 %top to ptr
  ret ptr %at
grow:
  %grown = call ptr @__ada_ss_extend(i64 %need)
  ret ptr %grown
}

; a mark: current chunk, bump pointer and its limit, restored as they
; were, so a release reads nothing
define linkonce_odr { ptr, i64, i64 } @__ada_sec_stack_mark() nounwind willreturn memory(read) {
entry:
  %chunk = load ptr, ptr @__ss_chunk
  %top = load i64, ptr @__ss_top
  %limit = load i64, ptr @__ss_limit
  %mark0 = insertvalue { ptr, i64, i64 } undef, ptr %chunk, 0
  %mark1 = insertvalue { ptr, i64, i64 } %mark0, i64 %top, 1
  %mark2 = insertvalue { ptr, i64, i64 } %mark1, i64 %limit, 2
  ret { ptr, i64, i64 } %mark2
}

define linkonce_odr void @__ada_sec_stack_release({ ptr, i64, i64 } %mark) nounwind willreturn {
entry:
  %chunk = extractvalue { ptr, i64, i64 } %mark, 0
  %top = extractvalue { ptr, i64, i64 } %mark, 1
  %limit = extractvalue { ptr, i64, i64 } %mark, 2
  store ptr %chunk, ptr @__ss_chunk
  store i64 %top, ptr @__ss_top
  store i64 %limit, ptr @__ss_limit
  ret void
}

define linkonce_odr void @__ada_cpu_relax() alwaysinline nounwind {
  call void asm sideeffect "pause", "~{memory}"()
  ret void
}

; sized for the largest host pthread objects (macOS: mutex 64, cond 48);
; zeroed storage is not a valid mutex or condition everywhere, so main
; initialises them through __ada_tasking_init before elaboration
@__rv_mutex = linkonce_odr global [64 x i8] zeroinitializer, align 8
define linkonce_odr void @__ada_rt_lock() {
entry:
  %rc_fast = call i32 @pthread_mutex_trylock(ptr @__rv_mutex)
  %got_fast = icmp eq i32 %rc_fast, 0
  br i1 %got_fast, label %out, label %spin
spin:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ]
  call void @__ada_cpu_relax()
  %rc_spun = call i32 @pthread_mutex_trylock(ptr @__rv_mutex)
  %got_spun = icmp eq i32 %rc_spun, 0
  br i1 %got_spun, label %out, label %more
more:
  %i2 = add i32 %i, 1
  %keep = icmp ult i32 %i2, 48
  br i1 %keep, label %again, label %block
again:
  br label %spin
block:
  %_l = call i32 @pthread_mutex_lock(ptr @__rv_mutex)
  br label %out
out:
  ret void
}
define linkonce_odr void @__ada_rt_unlock() {
  %_u = call i32 @pthread_mutex_unlock(ptr @__rv_mutex)
  ret void
}
; FUTEX_WAIT_BITSET (9) private (128) on the realtime clock (256),
; so the deadline is the absolute one __ada_rt_now_us reads, and
; FUTEX_WAKE (1) private wakes every bit set
; the one park in the runtime: spin while the word still reads
; %expected, then sleep on it until it changes or the absolute
; deadline passes; the spin is spent once, so a wait
; that has parked goes straight back to sleep on a spurious wake
define linkonce_odr i32 @__ada_wait_word(ptr %w, i32 %expected, ptr %parked, i32 %budget, i64 %deadline) {
entry:
  %ts = alloca [16 x i8], align 8
  br label %spin
spin:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ %budget, %leave ]
  %v = load atomic i32, ptr %w acquire, align 4
  %done = icmp ne i32 %v, %expected
  br i1 %done, label %out, label %pause
pause:
  %i2 = add i32 %i, 1
  %more = icmp ult i32 %i2, %budget
  br i1 %more, label %again, label %park
again:
  call void @__ada_cpu_relax()
  br label %spin
park:
  %now = call i64 @__ada_rt_now_us()
  %timed = icmp ne i64 %deadline, 9223372036854775807
  %past = icmp sge i64 %now, %deadline
  br i1 %past, label %expired, label %arm
arm:
  %_up = atomicrmw add ptr %parked, i32 1 seq_cst
  %recheck = load atomic i32, ptr %w seq_cst, align 4
  %moved = icmp ne i32 %recheck, %expected
  br i1 %moved, label %leave, label %sleep
sleep:
  br i1 %timed, label %clocked, label %wait
clocked:
  %sec = sdiv i64 %deadline, 1000000
  %rem = srem i64 %deadline, 1000000
  %ns = mul i64 %rem, 1000
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  store i64 %sec, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  store i64 %ns, ptr %nsp
  br label %wait
wait:
  %tsp = phi ptr [ %ts, %clocked ], [ null, %sleep ]
  %exp64 = sext i32 %expected to i64
  %_rc = call i64 (i64, ...) @syscall(i64 202, ptr %w, i64 393, i64 %exp64, ptr %tsp, ptr null, i64 4294967295)
  br label %leave
leave:
  %_down = atomicrmw sub ptr %parked, i32 1 seq_cst
  br label %spin
out:
  ret i32 0
expired:
  ret i32 1
}

; the fence orders the caller's store of the word before the read of
; the parked count, so no caller has to store it seq_cst itself
define linkonce_odr void @__ada_wake_word(ptr %w, ptr %parked) {
entry:
  fence seq_cst
  %asleep = load atomic i32, ptr %parked seq_cst, align 4
  %any = icmp ne i32 %asleep, 0
  br i1 %any, label %rouse, label %out
rouse:
  %_rc = call i64 (i64, ...) @syscall(i64 202, ptr %w, i64 129, i64 2147483647, ptr null)
  br label %out
out:
  ret void
}

; entered with the runtime lock held, which is why it may take the
; task's: that order is the one every path in the runtime keeps
define linkonce_odr void @__ada_release_callers(ptr %tcb) {
entry:
  %te = ptrtoint ptr @__exc.tasking_error to i64
  %qhp = getelementptr i8, ptr %tcb, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %svp = getelementptr i8, ptr %tcb, i64 88  ; Task_Control_Block.SERVED_RENDEZVOUS_LIST
  call void @__ada_task_lock(ptr %tcb)
  br label %qloop
qloop:
  %q = load ptr, ptr %qhp
  %qend = icmp eq ptr %q, null
  br i1 %qend, label %sloop, label %qrel
qrel:
  %qnxp = getelementptr i8, ptr %q, i64 32  ; Rendezvous_Record.NEXT
  %qnx = load ptr, ptr %qnxp
  store atomic ptr %qnx, ptr %qhp monotonic, align 8
  %qep = getelementptr i8, ptr %q, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %qep
  %qcp = getelementptr i8, ptr %q, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %qwp = getelementptr i8, ptr %q, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %qcp seq_cst, align 4
  call void @__ada_wake_word(ptr %qcp, ptr %qwp)
  br label %qloop
sloop:
  %s = load ptr, ptr %svp
  %send = icmp eq ptr %s, null
  br i1 %send, label %done, label %srel
srel:
  %snxp = getelementptr i8, ptr %s, i64 32  ; Rendezvous_Record.NEXT
  %snx = load ptr, ptr %snxp
  store ptr %snx, ptr %svp
  %sep = getelementptr i8, ptr %s, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %sep
  %scp = getelementptr i8, ptr %s, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %swp = getelementptr i8, ptr %s, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %scp seq_cst, align 4
  call void @__ada_wake_word(ptr %scp, ptr %swp)
  br label %sloop
done:
  call void @__ada_task_unlock(ptr %tcb)
  ret void
}

define linkonce_odr void @__ada_rv_init(ptr %rv, ptr %task, i64 %entry_idx, ptr %params) nounwind {
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  store ptr %task, ptr %tp
  %ip = getelementptr i8, ptr %rv, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  store i64 %entry_idx, ptr %ip
  %pp = getelementptr i8, ptr %rv, i64 16  ; Rendezvous_Record.PARAMETER_BLOCK
  store ptr %params, ptr %pp
  %cfp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  store i32 0, ptr %cfp
  %wpp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store i32 0, ptr %wpp
  %nxp = getelementptr i8, ptr %rv, i64 32  ; Rendezvous_Record.NEXT
  store ptr null, ptr %nxp
  %exp = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 0, ptr %exp
  %emp = getelementptr i8, ptr %rv, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr null, ptr %emp
; a call starts on the server it names, may be withdrawn while it is
;   queued, and has no deadline until its caller gives it one
  %dlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  store i64 9223372036854775807, ptr %dlp
  %callerp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = call ptr @__ada_self()
  store ptr %caller, ptr %callerp
  %tkp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  store i8 0, ptr %tkp
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  store i8 1, ptr %canp
  %rqp = getelementptr i8, ptr %rv, i64 74  ; Rendezvous_Record.REQUEUED
  store i8 0, ptr %rqp
  ret void
}

; a call joins its queue at the tail, in arrival order, under the lock
; of whatever owns the queue -- a task's, or a protected object's
define linkonce_odr void @__ada_queue_append(ptr %qhp, ptr %rv) {
entry:
  br label %walk
walk:
  %linkp = phi ptr [ %qhp, %entry ], [ %nxp, %adv ]
  %cur = load ptr, ptr %linkp
  %tail = icmp eq ptr %cur, null
  br i1 %tail, label %append, label %adv
adv:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  br label %walk
append:
  store atomic ptr %rv, ptr %linkp seq_cst, align 8
  ret void
}

; E'COUNT: the calls queued for entry %entry_idx, under the same lock
define linkonce_odr i32 @__ada_queue_count(ptr %qhp, i64 %entry_idx) {
entry:
  %head = load ptr, ptr %qhp
  br label %walk
walk:
  %cur = phi ptr [ %head, %entry ], [ %nx, %adv ]
  %n = phi i32 [ 0, %entry ], [ %n2, %adv ]
  %end = icmp eq ptr %cur, null
  br i1 %end, label %out, label %adv
adv:
  %ip = getelementptr i8, ptr %cur, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %iv = load i64, ptr %ip
  %hit = icmp eq i64 %iv, %entry_idx
  %inc = zext i1 %hit to i32
  %n2 = add i32 %n, %inc
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %nx = load ptr, ptr %nxp
  br label %walk
out:
  ret i32 %n
}

; completion (RM 9.4): the task accepts no more calls, so every caller
; queued or served is released with TASKING_ERROR, and whoever waits
; on this block's word -- an activator, a caller awaiting its
; teardown, a dependent at a terminate alternative -- is told.  Run
; under the runtime lock
define linkonce_odr void @__ada_task_complete(ptr %tcb, i8 %terminated) {
entry:
  %cp = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  store i8 1, ptr %cp
  %dead = icmp ne i8 %terminated, 0
  br i1 %dead, label %mark, label %release
mark:
  %tp = getelementptr i8, ptr %tcb, i64 58  ; Task_Control_Block.TERMINATED
  store atomic i8 1, ptr %tp release, align 1
  br label %release
release:
  call void @__ada_release_callers(ptr %tcb)
  call void @__ada_task_signal(ptr %tcb)
  ret void
}

; Exception handling runtime
; ---- Raising an exception: a single-phase forced unwind, which runs
;      each protected frame's landing pad and stops at the first that
;      keeps the exception; the stop function reports and terminates
;      when the walk runs out of stack ----
@__ada_unwind_exception = linkonce_odr thread_local(initialexec) global { i64, ptr, [6 x i64] } { i64 4702955620516648019, ptr null, [6 x i64] zeroinitializer }, align 16

define linkonce_odr i32 @__ada_unwind_stop(i32 %version, i32 %actions, i64 %class,
    ptr %exception, ptr %context, ptr %argument) nounwind uwtable {
  %at_end_bit = and i32 %actions, 16  ; _UA_END_OF_STACK
  %at_end = icmp ne i32 %at_end_bit, 0
  br i1 %at_end, label %unhandled, label %keep_going
unhandled:
  call void @__ada_report_unhandled()
  unreachable
keep_going:
  ret i32 0  ; _URC_NO_REASON
}

define linkonce_odr void @__ada_report_unhandled() noreturn nounwind cold {
entry:
  %exc_name = load ptr, ptr @__current_exception
  %detail = load ptr, ptr @__reported_detail
  %silent = icmp eq ptr %detail, null
  br i1 %silent, label %report, label %measure
measure:
  %measured = call i64 @strlen(ptr %detail)
  br label %report
report:
  %length = phi i64 [ 0, %entry ], [ %measured, %measure ]
  %format = call ptr @__ada_occurrence_format(ptr %detail, i64 %length)
  %precision = trunc i64 %length to i32
  call i32 (ptr, ...) @printf (ptr %format, ptr @.occurrence.unhandled, ptr %exc_name, i32 %precision, ptr %detail)
  call void @exit (i32 1)
  unreachable
}

define linkonce_odr void @__ada_raise(i64 %exc_id) uwtable noinline cold {
entry:
  %idp = inttoptr i64 %exc_id to ptr
  store ptr %idp, ptr @__current_exception
  %pending = load ptr, ptr @__pending_detail
  store ptr %pending, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  %site_p = call ptr @llvm.returnaddress(i32 0)
  %site = ptrtoint ptr %site_p to i64
  %slot_p = call ptr @llvm.addressofreturnaddress.p0()
  %slot = ptrtoint ptr %slot_p to i64
  %sp0 = add i64 %slot, 8
  %h = lshr i64 %site, 4
  %idx = and i64 %h, 15
  %row = getelementptr [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }], ptr @__ada_unwind_path, i64 0, i64 %idx
  %tag = load i64, ptr %row
  %hit = icmp eq i64 %tag, %site
  br i1 %hit, label %known, label %unknown
known:
  %state_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 1
  %state = load i64, ptr %state_p
  %is_leap = icmp eq i64 %state, 1
  br i1 %is_leap, label %try_leap, label %settled
settled:
  %is_never = icmp eq i64 %state, 2
  br i1 %is_never, label %go_slow, label %unknown
try_leap:
  %ok = call i64 @__ada_unwind_prepare(ptr %row, i64 %sp0)
  %valid = icmp ne i64 %ok, 0
  br i1 %valid, label %leap, label %unknown
unknown:
  call void @__ada_unwind_record(i64 %site, i64 %sp0)
  br label %go_slow
leap:
  %blk = ptrtoint ptr @__ada_unwind_block to i64
  musttail call void @__ada_unwind_leap(i64 %blk)
  ret void
go_slow:
  %reason = tail call i32 @_Unwind_ForcedUnwind(ptr @__ada_unwind_exception,
      ptr @__ada_unwind_stop, ptr null)
  ret void
}

define linkonce_odr void @__ada_reraise() uwtable noinline cold {
  %exc = call i64 @__ada_current_exception()
  %detail = load ptr, ptr @__reported_detail
  store ptr %detail, ptr @__pending_detail
  tail call void @__ada_raise(i64 %exc)
  ret void
}

; ---- Choosing a frame's landing pad: a per-task direct-mapped cache
;      over the frame tables, so a site is decoded once and not once
;      per raise ----
@__ada_unwind_cache = linkonce_odr thread_local(initialexec) global [128 x { i64, i64 }] zeroinitializer, align 16

define linkonce_odr i32 @__ada_personality(i32 %version, i32 %actions, i64 %class,
    ptr %exception, ptr %context) nounwind uwtable {
entry:
  %at_insn = alloca i32, align 4
  %searching = and i32 %actions, 1
  %in_search = icmp ne i32 %searching, 0
  br i1 %in_search, label %onward, label %resolve
resolve:
  store i32 0, ptr %at_insn
  %ip = call i64 @_Unwind_GetIPInfo(ptr %context, ptr %at_insn)
  %before = load i32, ptr %at_insn
  %is_before = icmp ne i32 %before, 0
  %step = select i1 %is_before, i64 0, i64 1
  %site = sub i64 %ip, %step
  %row = lshr i64 %site, 4
  %slot = and i64 %row, 127
  %tagp = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %slot, i32 0
  %padp = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %slot, i32 1
  %tag = load i64, ptr %tagp
  %hit = icmp eq i64 %tag, %site
  br i1 %hit, label %remembered, label %decode
remembered:
  %pad = load i64, ptr %padp
  %passes_through = icmp eq i64 %pad, 0
  br i1 %passes_through, label %onward, label %install
install:
  %object = ptrtoint ptr %exception to i64
  call void @_Unwind_SetGR(ptr %context, i32 0, i64 %object)
  call void @_Unwind_SetGR(ptr %context, i32 1, i64 0)
  call void @_Unwind_SetIP(ptr %context, i64 %pad)
  ret i32 7
onward:
  ret i32 8
decode:
  %verdict = call i32 @__gcc_personality_v0(i32 %version, i32 %actions,
      i64 %class, ptr %exception, ptr %context)
  %took_it = icmp eq i32 %verdict, 7
  %passed = icmp eq i32 %verdict, 8
  %answered = or i1 %took_it, %passed
  br i1 %answered, label %remember, label %verbatim
remember:
  %found = call i64 @_Unwind_GetIP(ptr %context)
  %learned = select i1 %took_it, i64 %found, i64 0
  store i64 %learned, ptr %padp
  store i64 %site, ptr %tagp
  ret i32 %verdict
verbatim:
  ret i32 %verdict
}

@__ada_unwind_path = linkonce_odr thread_local(initialexec) global [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }] zeroinitializer, align 16
@__ada_unwind_block = linkonce_odr thread_local(initialexec) global [10 x i64] zeroinitializer, align 16
define linkonce_odr void @__ada_unwind_leap(i64 %blk) naked noinline nounwind {
  call void asm sideeffect "movq (%rdi), %rax\0A\09testb $$1, %al\0A\09je 1f\0A\09movq 8(%rdi), %rbx\0A1:\0A\09testb $$2, %al\0A\09je 2f\0A\09movq 16(%rdi), %rbp\0A2:\0A\09testb $$4, %al\0A\09je 3f\0A\09movq 24(%rdi), %r12\0A3:\0A\09testb $$8, %al\0A\09je 4f\0A\09movq 32(%rdi), %r13\0A4:\0A\09testb $$16, %al\0A\09je 5f\0A\09movq 40(%rdi), %r14\0A5:\0A\09testb $$32, %al\0A\09je 6f\0A\09movq 48(%rdi), %r15\0A6:\0A\09movq 72(%rdi), %rax\0A\09movq 64(%rdi), %rcx\0A\09movq 56(%rdi), %rsp\0A\09xorl %edx, %edx\0A\09jmpq *%rcx", ""()
  unreachable
}
define linkonce_odr i64 @__ada_unwind_prepare(ptr %row, i64 %sp0) nounwind {
entry:
  %nf_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 2
  %nf = load i64, ptr %nf_p
  %pad_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 4
  %pad = load i64, ptr %pad_p
  br label %frame
frame:
  %i = phi i64 [ 0, %entry ], [ %i_next, %frame_done ]
  %cfa = phi i64 [ %sp0, %entry ], [ %cfa_next, %frame_done ]
  %mask = phi i64 [ 0, %entry ], [ %mask_next, %frame_done ]
  %done = icmp uge i64 %i, %nf
  br i1 %done, label %commit, label %check
check:
  %ra_want_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 0
  %ra_want = load i64, ptr %ra_want_p
  %k_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 1
  %k = load i64, ptr %k_p
  %cfa_next = add i64 %cfa, %k
  %rao_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 2
  %rao = load i64, ptr %rao_p
  %ra_at = add i64 %cfa_next, %rao
  %ra_ptr = inttoptr i64 %ra_at to ptr
  %ra = load i64, ptr %ra_ptr
  %same = icmp eq i64 %ra, %ra_want
  br i1 %same, label %saves, label %fail
saves:
  %m_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 3
  %m = load i64, ptr %m_p
  %mask_next = or i64 %mask, %m
  br label %reg
reg:
  %j = phi i64 [ 0, %saves ], [ %j_next, %reg_next ]
  %j_done = icmp uge i64 %j, 6
  br i1 %j_done, label %frame_done, label %reg_test
reg_test:
  %bit = shl i64 1, %j
  %has = and i64 %m, %bit
  %saved = icmp ne i64 %has, 0
  br i1 %saved, label %reg_load, label %reg_next
reg_load:
  %j4 = add i64 %j, 4
  %o_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 %j4
  %o = load i64, ptr %o_p
  %addr = add i64 %cfa_next, %o
  %v_ptr = inttoptr i64 %addr to ptr
  %v = load i64, ptr %v_ptr
  %b_ix = add i64 %j, 1
  %b_p = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 %b_ix
  store i64 %v, ptr %b_p
  br label %reg_next
reg_next:
  %j_next = add i64 %j, 1
  br label %reg
frame_done:
  %i_next = add i64 %i, 1
  br label %frame
commit:
  store i64 %mask, ptr @__ada_unwind_block
  %sp_p = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 7
  store i64 %cfa, ptr %sp_p
  %padslot = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 8
  store i64 %pad, ptr %padslot
  %exc = ptrtoint ptr @__ada_unwind_exception to i64
  %excslot = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 9
  store i64 %exc, ptr %excslot
  ret i64 1
fail:
  ret i64 0
}
define linkonce_odr i64 @__ada_eh_read_uleb(ptr %cur) nounwind {
entry:
  %p0 = load ptr, ptr %cur
  br label %byte
byte:
  %p = phi ptr [ %p0, %entry ], [ %pn, %again ]
  %val = phi i64 [ 0, %entry ], [ %val2, %again ]
  %shift = phi i64 [ 0, %entry ], [ %shift2, %again ]
  %b = load i8, ptr %p, align 1
  %pn = getelementptr i8, ptr %p, i64 1
  %b64 = zext i8 %b to i64
  %low = and i64 %b64, 127
  %cap = icmp ult i64 %shift, 64
  %sh_amt = select i1 %cap, i64 %shift, i64 0
  %piece = shl i64 %low, %sh_amt
  %masked = select i1 %cap, i64 %piece, i64 0
  %val2 = or i64 %val, %masked
  %shift2 = add i64 %shift, 7
  %more = icmp ugt i64 %b64, 127
  br i1 %more, label %again, label %done
again:
  br label %byte
done:
  store ptr %pn, ptr %cur
  ret i64 %val2
}
define linkonce_odr i64 @__ada_eh_read_sleb(ptr %cur) nounwind {
entry:
  %p0 = load ptr, ptr %cur
  br label %byte
byte:
  %p = phi ptr [ %p0, %entry ], [ %pn, %again ]
  %val = phi i64 [ 0, %entry ], [ %val2, %again ]
  %shift = phi i64 [ 0, %entry ], [ %shift2, %again ]
  %b = load i8, ptr %p, align 1
  %pn = getelementptr i8, ptr %p, i64 1
  %b64 = zext i8 %b to i64
  %low = and i64 %b64, 127
  %cap = icmp ult i64 %shift, 64
  %sh_amt = select i1 %cap, i64 %shift, i64 0
  %piece = shl i64 %low, %sh_amt
  %masked = select i1 %cap, i64 %piece, i64 0
  %val2 = or i64 %val, %masked
  %shift2 = add i64 %shift, 7
  %more = icmp ugt i64 %b64, 127
  br i1 %more, label %again, label %done
again:
  br label %byte
done:
  store ptr %pn, ptr %cur
  %has_room = icmp ult i64 %shift2, 64
  %sign = and i64 %b64, 64
  %negative = icmp ne i64 %sign, 0
  %do_ext = and i1 %negative, %has_room
  %sh_ext = select i1 %has_room, i64 %shift2, i64 0
  %ones = shl i64 -1, %sh_ext
  %extended = or i64 %val2, %ones
  %res = select i1 %do_ext, i64 %extended, i64 %val2
  ret i64 %res
}
define linkonce_odr i64 @__ada_eh_read_pointer(ptr %cur, i64 %enc) nounwind {
entry:
  %p = load ptr, ptr %cur
  %p_i = ptrtoint ptr %p to i64
  %low = and i64 %enc, 15
  %app = and i64 %enc, 112
  %abs = icmp eq i64 %app, 0
  %pcrel = icmp eq i64 %app, 16
  %app_ok = or i1 %abs, %pcrel
  br i1 %app_ok, label %size, label %fail
size:
  switch i64 %low, label %fail [
    i64 0, label %d8
    i64 4, label %d8
    i64 12, label %d8
    i64 3, label %d4u
    i64 11, label %d4s
  ]
d4u:
  %vu32 = load i32, ptr %p, align 1
  %vu = zext i32 %vu32 to i64
  br label %join
d4s:
  %vs32 = load i32, ptr %p, align 1
  %vs = sext i32 %vs32 to i64
  br label %join
d8:
  %v64 = load i64, ptr %p, align 1
  br label %join
join:
  %val = phi i64 [ %vu, %d4u ], [ %vs, %d4s ], [ %v64, %d8 ]
  %adv = phi i64 [ 4, %d4u ], [ 4, %d4s ], [ 8, %d8 ]
  %pn = getelementptr i8, ptr %p, i64 %adv
  store ptr %pn, ptr %cur
  %base = select i1 %pcrel, i64 %p_i, i64 0
  %raw = add i64 %base, %val
  %null_raw = icmp eq i64 %raw, 0
  br i1 %null_raw, label %fail, label %maybe_ind
maybe_ind:
  %indbit = and i64 %enc, 128
  %ind = icmp ne i64 %indbit, 0
  br i1 %ind, label %deref, label %direct
deref:
  %slot_ptr = inttoptr i64 %raw to ptr
  %final = load i64, ptr %slot_ptr, align 8
  ret i64 %final
direct:
  ret i64 %raw
fail:
  ret i64 0
}
define linkonce_odr i64 @__ada_eh_reg_slot(i64 %reg) nounwind {
entry:
  switch i64 %reg, label %none [
    i64 3, label %s0
    i64 6, label %s1
    i64 12, label %s2
    i64 13, label %s3
    i64 14, label %s4
    i64 15, label %s5
    i64 16, label %s6
  ]
s0:
  ret i64 0
s1:
  ret i64 1
s2:
  ret i64 2
s3:
  ret i64 3
s4:
  ret i64 4
s5:
  ret i64 5
s6:
  ret i64 6
none:
  ret i64 -1
}
define linkonce_odr i64 @__ada_eh_cie_parse(ptr %cie, ptr %meta) nounwind {
entry:
  %cur = alloca ptr, align 8
  %len32 = load i32, ptr %cie, align 1
  %huge = icmp eq i32 %len32, -1
  br i1 %huge, label %fail, label %len_ok
len_ok:
  %len = zext i32 %len32 to i64
  %cie_i = ptrtoint ptr %cie to i64
  %body_i = add i64 %cie_i, 4
  %end_i = add i64 %body_i, %len
  %id_p = getelementptr i8, ptr %cie, i64 4
  %id = load i32, ptr %id_p, align 1
  %is_cie = icmp eq i32 %id, 0
  br i1 %is_cie, label %id_ok, label %fail
id_ok:
  %v_p = getelementptr i8, ptr %cie, i64 8
  %v = load i8, ptr %v_p, align 1
  %v1 = icmp eq i8 %v, 1
  %v3 = icmp eq i8 %v, 3
  %v_ok = or i1 %v1, %v3
  br i1 %v_ok, label %find_nul, label %fail
find_nul:
  %aug0 = getelementptr i8, ptr %cie, i64 9
  br label %nul
nul:
  %np = phi ptr [ %aug0, %find_nul ], [ %npn, %nul_more ]
  %c = load i8, ptr %np, align 1
  %endstr = icmp eq i8 %c, 0
  br i1 %endstr, label %fields, label %nul_more
nul_more:
  %npn = getelementptr i8, ptr %np, i64 1
  br label %nul
fields:
  %after_nul = getelementptr i8, ptr %np, i64 1
  store ptr %after_nul, ptr %cur
  %code = call i64 @__ada_eh_read_uleb(ptr %cur)
  %data = call i64 @__ada_eh_read_sleb(ptr %cur)
  %ra = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ra_ok = icmp eq i64 %ra, 16
  br i1 %ra_ok, label %defaults, label %fail
defaults:
  %m0 = getelementptr [8 x i64], ptr %meta, i64 0, i64 0
  store i64 %code, ptr %m0
  %m1 = getelementptr [8 x i64], ptr %meta, i64 0, i64 1
  store i64 %data, ptr %m1
  %m2 = getelementptr [8 x i64], ptr %meta, i64 0, i64 2
  store i64 0, ptr %m2
  %m3 = getelementptr [8 x i64], ptr %meta, i64 0, i64 3
  store i64 0, ptr %m3
  %m5 = getelementptr [8 x i64], ptr %meta, i64 0, i64 5
  store i64 %end_i, ptr %m5
  %m6 = getelementptr [8 x i64], ptr %meta, i64 0, i64 6
  store i64 0, ptr %m6
  %a0 = load i8, ptr %aug0, align 1
  %noaug = icmp eq i8 %a0, 0
  br i1 %noaug, label %plain, label %need_z
plain:
  %ip = load ptr, ptr %cur
  %ip_i = ptrtoint ptr %ip to i64
  %m4a = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  store i64 %ip_i, ptr %m4a
  ret i64 0
need_z:
  %isz = icmp eq i8 %a0, 122
  br i1 %isz, label %zed, label %fail
zed:
  %alen = call i64 @__ada_eh_read_uleb(ptr %cur)
  %adp = load ptr, ptr %cur
  %adp_i = ptrtoint ptr %adp to i64
  %instr_i = add i64 %adp_i, %alen
  %m4b = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  store i64 %instr_i, ptr %m4b
  store i64 1, ptr %m6
  %aug1 = getelementptr i8, ptr %aug0, i64 1
  br label %ach
ach:
  %ap = phi ptr [ %aug1, %zed ], [ %apn, %ach_next ]
  %ac = load i8, ptr %ap, align 1
  switch i8 %ac, label %fail [
    i8 0, label %done
    i8 80, label %pers
    i8 76, label %lsda
    i8 82, label %renc
  ]
pers:
  %pe_p = load ptr, ptr %cur
  %pe = load i8, ptr %pe_p, align 1
  %pe_n = getelementptr i8, ptr %pe_p, i64 1
  store ptr %pe_n, ptr %cur
  %pe64 = zext i8 %pe to i64
  %pv = call i64 @__ada_eh_read_pointer(ptr %cur, i64 %pe64)
  %pv0 = icmp eq i64 %pv, 0
  br i1 %pv0, label %fail, label %pers_ok
pers_ok:
  store i64 %pv, ptr %m2
  br label %ach_next
lsda:
  %lp = load ptr, ptr %cur
  %lp_n = getelementptr i8, ptr %lp, i64 1
  store ptr %lp_n, ptr %cur
  br label %ach_next
renc:
  %rp = load ptr, ptr %cur
  %re = load i8, ptr %rp, align 1
  %rp_n = getelementptr i8, ptr %rp, i64 1
  store ptr %rp_n, ptr %cur
  %re64 = zext i8 %re to i64
  store i64 %re64, ptr %m3
  br label %ach_next
ach_next:
  %apn = getelementptr i8, ptr %ap, i64 1
  br label %ach
done:
  ret i64 0
fail:
  ret i64 1
}
define linkonce_odr i64 @__ada_eh_frame_rules(i64 %pc_begin, i64 %target, ptr %ci_start, ptr %ci_end, ptr %fi_start, ptr %fi_end, i64 %code_align, i64 %data_align, i64 %lax, ptr %out) nounwind {
entry:
  %cur = alloca ptr, align 8
  %loc = alloca i64, align 8
  %cfa_reg = alloca i64, align 8
  %cfa_off = alloca i64, align 8
  %mask = alloca i64, align 8
  %offs = alloca [7 x i64], align 8
  %cie_mask = alloca i64, align 8
  %cie_offs = alloca [7 x i64], align 8
  %rs_creg = alloca [4 x i64], align 8
  %rs_coff = alloca [4 x i64], align 8
  %rs_mask = alloca [4 x i64], align 8
  %rs_offs = alloca [28 x i64], align 8
  %rs_top = alloca i64, align 8
  %phase = alloca i64, align 8
  %strict = icmp eq i64 %lax, 0
  store ptr %ci_start, ptr %cur
  store i64 %pc_begin, ptr %loc
  store i64 0, ptr %cfa_reg
  store i64 0, ptr %cfa_off
  store i64 0, ptr %mask
  store i64 0, ptr %cie_mask
  store i64 0, ptr %rs_top
  store i64 0, ptr %phase
  br label %step
step:
  %p = load ptr, ptr %cur
  %ph = load i64, ptr %phase
  %in_cie = icmp eq i64 %ph, 0
  %pend = select i1 %in_cie, ptr %ci_end, ptr %fi_end
  %p_i = ptrtoint ptr %p to i64
  %e_i = ptrtoint ptr %pend to i64
  %more = icmp ult i64 %p_i, %e_i
  br i1 %more, label %fetch, label %phase_end
phase_end:
  br i1 %in_cie, label %to_fde, label %finish
to_fde:
  %m0 = load i64, ptr %mask
  store i64 %m0, ptr %cie_mask
  br label %snap
snap:
  %si = phi i64 [ 0, %to_fde ], [ %si_n, %snap ]
  %s_src = getelementptr [7 x i64], ptr %offs, i64 0, i64 %si
  %s_v = load i64, ptr %s_src
  %s_dst = getelementptr [7 x i64], ptr %cie_offs, i64 0, i64 %si
  store i64 %s_v, ptr %s_dst
  %si_n = add i64 %si, 1
  %s_done = icmp uge i64 %si_n, 7
  br i1 %s_done, label %snapped, label %snap
snapped:
  store ptr %fi_start, ptr %cur
  store i64 1, ptr %phase
  br label %step
fetch:
  %op8 = load i8, ptr %p, align 1
  %p1 = getelementptr i8, ptr %p, i64 1
  store ptr %p1, ptr %cur
  %op = zext i8 %op8 to i64
  %hi = lshr i64 %op, 6
  switch i64 %hi, label %ext [
    i64 1, label %adv_small
    i64 2, label %off_small
    i64 3, label %restore_op
  ]
adv_small:
  %d_s = and i64 %op, 63
  br label %advance
adv1:
  %pa1 = load ptr, ptr %cur
  %b1 = load i8, ptr %pa1, align 1
  %pa1n = getelementptr i8, ptr %pa1, i64 1
  store ptr %pa1n, ptr %cur
  %d1 = zext i8 %b1 to i64
  br label %advance
adv2:
  %pa2 = load ptr, ptr %cur
  %b2 = load i16, ptr %pa2, align 1
  %pa2n = getelementptr i8, ptr %pa2, i64 2
  store ptr %pa2n, ptr %cur
  %d2 = zext i16 %b2 to i64
  br label %advance
adv4:
  %pa4 = load ptr, ptr %cur
  %b4 = load i32, ptr %pa4, align 1
  %pa4n = getelementptr i8, ptr %pa4, i64 4
  store ptr %pa4n, ptr %cur
  %d4 = zext i32 %b4 to i64
  br label %advance
advance:
  %adelta = phi i64 [ %d_s, %adv_small ], [ %d1, %adv1 ], [ %d2, %adv2 ], [ %d4, %adv4 ]
  %scaled = mul i64 %adelta, %code_align
  %l0 = load i64, ptr %loc
  %l1 = add i64 %l0, %scaled
  store i64 %l1, ptr %loc
  %past = icmp ugt i64 %l1, %target
  %stop = and i1 %past, %strict
  br i1 %stop, label %finish, label %step
off_small:
  %r_s = and i64 %op, 63
  %n_s = call i64 @__ada_eh_read_uleb(ptr %cur)
  %o_s = mul i64 %n_s, %data_align
  br label %setrule
off_ext:
  %r_e = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n_e = call i64 @__ada_eh_read_uleb(ptr %cur)
  %o_e = mul i64 %n_e, %data_align
  br label %setrule
off_sf:
  %r_f = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n_f = call i64 @__ada_eh_read_sleb(ptr %cur)
  %o_f = mul i64 %n_f, %data_align
  br label %setrule
setrule:
  %sreg = phi i64 [ %r_s, %off_small ], [ %r_e, %off_ext ], [ %r_f, %off_sf ]
  %soff = phi i64 [ %o_s, %off_small ], [ %o_e, %off_ext ], [ %o_f, %off_sf ]
  %slot = call i64 @__ada_eh_reg_slot(i64 %sreg)
  %untracked = icmp slt i64 %slot, 0
  br i1 %untracked, label %step, label %set2
set2:
  %m1 = load i64, ptr %mask
  %bit = shl i64 1, %slot
  %m2 = or i64 %m1, %bit
  store i64 %m2, ptr %mask
  %o_p = getelementptr [7 x i64], ptr %offs, i64 0, i64 %slot
  store i64 %soff, ptr %o_p
  br label %step
restore_op:
  %r_r = and i64 %op, 63
  br label %dorestore
restore_ext:
  %r_x = call i64 @__ada_eh_read_uleb(ptr %cur)
  br label %dorestore
dorestore:
  %rreg = phi i64 [ %r_r, %restore_op ], [ %r_x, %restore_ext ]
  %ph_r = load i64, ptr %phase
  %in_cie_r = icmp eq i64 %ph_r, 0
  br i1 %in_cie_r, label %refuse, label %dorestore2
dorestore2:
  %slot_r = call i64 @__ada_eh_reg_slot(i64 %rreg)
  %untracked_r = icmp slt i64 %slot_r, 0
  br i1 %untracked_r, label %step, label %dorestore3
dorestore3:
  %cm = load i64, ptr %cie_mask
  %cbit = shl i64 1, %slot_r
  %chas = and i64 %cm, %cbit
  %m3 = load i64, ptr %mask
  %cinv = xor i64 %cbit, -1
  %m3c = and i64 %m3, %cinv
  %m4 = or i64 %m3c, %chas
  store i64 %m4, ptr %mask
  %co_p = getelementptr [7 x i64], ptr %cie_offs, i64 0, i64 %slot_r
  %cov = load i64, ptr %co_p
  %o_p2 = getelementptr [7 x i64], ptr %offs, i64 0, i64 %slot_r
  store i64 %cov, ptr %o_p2
  br label %step
ext:
  switch i64 %op, label %refuse [
    i64 0, label %step
    i64 2, label %adv1
    i64 3, label %adv2
    i64 4, label %adv4
    i64 5, label %off_ext
    i64 6, label %restore_ext
    i64 7, label %undef_op
    i64 8, label %sameval
    i64 9, label %reg_op
    i64 10, label %remember
    i64 11, label %recall
    i64 12, label %def_cfa
    i64 13, label %def_cfa_reg
    i64 14, label %def_cfa_off
    i64 15, label %cfa_expr
    i64 16, label %expr_op
    i64 17, label %off_sf
    i64 18, label %def_cfa_sf
    i64 19, label %def_cfa_off_sf
    i64 20, label %val_off
    i64 21, label %val_off_sf
    i64 22, label %val_expr
    i64 46, label %args_size
  ]
undef_op:
  %r_u = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_u = call i64 @__ada_eh_reg_slot(i64 %r_u)
  %tracked_u = icmp sge i64 %slot_u, 0
  br i1 %tracked_u, label %refuse, label %step
sameval:
  %r_v = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_v = call i64 @__ada_eh_reg_slot(i64 %r_v)
  %untracked_v = icmp slt i64 %slot_v, 0
  br i1 %untracked_v, label %step, label %sameval2
sameval2:
  %is_ra = icmp eq i64 %slot_v, 6
  br i1 %is_ra, label %refuse, label %sameval3
sameval3:
  %vbit = shl i64 1, %slot_v
  %vinv = xor i64 %vbit, -1
  %m5 = load i64, ptr %mask
  %m6 = and i64 %m5, %vinv
  store i64 %m6, ptr %mask
  br label %step
reg_op:
  %r_a = call i64 @__ada_eh_read_uleb(ptr %cur)
  %r_b = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_a = call i64 @__ada_eh_reg_slot(i64 %r_a)
  %tracked_a = icmp sge i64 %slot_a, 0
  br i1 %tracked_a, label %refuse, label %step
remember:
  %t = load i64, ptr %rs_top
  %full = icmp uge i64 %t, 4
  br i1 %full, label %refuse, label %push
push:
  %cr_now = load i64, ptr %cfa_reg
  %rc_p = getelementptr [4 x i64], ptr %rs_creg, i64 0, i64 %t
  store i64 %cr_now, ptr %rc_p
  %co_now = load i64, ptr %cfa_off
  %ro_p = getelementptr [4 x i64], ptr %rs_coff, i64 0, i64 %t
  store i64 %co_now, ptr %ro_p
  %m_now = load i64, ptr %mask
  %rm_p = getelementptr [4 x i64], ptr %rs_mask, i64 0, i64 %t
  store i64 %m_now, ptr %rm_p
  %t7 = mul i64 %t, 7
  br label %push_reg
push_reg:
  %pi = phi i64 [ 0, %push ], [ %pi_n, %push_reg ]
  %ps = getelementptr [7 x i64], ptr %offs, i64 0, i64 %pi
  %pv2 = load i64, ptr %ps
  %pdx = add i64 %t7, %pi
  %pd = getelementptr [28 x i64], ptr %rs_offs, i64 0, i64 %pdx
  store i64 %pv2, ptr %pd
  %pi_n = add i64 %pi, 1
  %p_done = icmp uge i64 %pi_n, 7
  br i1 %p_done, label %pushed, label %push_reg
pushed:
  %t1 = add i64 %t, 1
  store i64 %t1, ptr %rs_top
  br label %step
recall:
  %t2 = load i64, ptr %rs_top
  %none = icmp eq i64 %t2, 0
  br i1 %none, label %refuse, label %pop
pop:
  %t3 = sub i64 %t2, 1
  store i64 %t3, ptr %rs_top
  %qc_p = getelementptr [4 x i64], ptr %rs_creg, i64 0, i64 %t3
  %qc = load i64, ptr %qc_p
  store i64 %qc, ptr %cfa_reg
  %qo_p = getelementptr [4 x i64], ptr %rs_coff, i64 0, i64 %t3
  %qo = load i64, ptr %qo_p
  store i64 %qo, ptr %cfa_off
  %qm_p = getelementptr [4 x i64], ptr %rs_mask, i64 0, i64 %t3
  %qm = load i64, ptr %qm_p
  store i64 %qm, ptr %mask
  %t37 = mul i64 %t3, 7
  br label %pop_reg
pop_reg:
  %qi = phi i64 [ 0, %pop ], [ %qi_n, %pop_reg ]
  %qdx = add i64 %t37, %qi
  %qs = getelementptr [28 x i64], ptr %rs_offs, i64 0, i64 %qdx
  %qv = load i64, ptr %qs
  %qd = getelementptr [7 x i64], ptr %offs, i64 0, i64 %qi
  store i64 %qv, ptr %qd
  %qi_n = add i64 %qi, 1
  %q_done = icmp uge i64 %qi_n, 7
  br i1 %q_done, label %step, label %pop_reg
def_cfa:
  %cr = call i64 @__ada_eh_read_uleb(ptr %cur)
  %co = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %cr, ptr %cfa_reg
  store i64 %co, ptr %cfa_off
  br label %step
def_cfa_reg:
  %cr2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %cr2, ptr %cfa_reg
  br label %step
def_cfa_off:
  %co2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %co2, ptr %cfa_off
  br label %step
cfa_expr:
  %el = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep = load ptr, ptr %cur
  %ep_n = getelementptr i8, ptr %ep, i64 %el
  store ptr %ep_n, ptr %cur
  br i1 %strict, label %refuse, label %step
expr_op:
  %er = call i64 @__ada_eh_read_uleb(ptr %cur)
  %el2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep2 = load ptr, ptr %cur
  %ep2_n = getelementptr i8, ptr %ep2, i64 %el2
  store ptr %ep2_n, ptr %cur
  %slot_e = call i64 @__ada_eh_reg_slot(i64 %er)
  %tracked_e = icmp sge i64 %slot_e, 0
  %bad_e = and i1 %tracked_e, %strict
  br i1 %bad_e, label %refuse, label %step
def_cfa_sf:
  %cr3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n3 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %co3 = mul i64 %n3, %data_align
  store i64 %cr3, ptr %cfa_reg
  store i64 %co3, ptr %cfa_off
  br label %step
def_cfa_off_sf:
  %n4 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %co4 = mul i64 %n4, %data_align
  store i64 %co4, ptr %cfa_off
  br label %step
val_off:
  %rv = call i64 @__ada_eh_read_uleb(ptr %cur)
  %nv = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_w = call i64 @__ada_eh_reg_slot(i64 %rv)
  %tracked_w = icmp sge i64 %slot_w, 0
  %bad_w = and i1 %tracked_w, %strict
  br i1 %bad_w, label %refuse, label %step
val_off_sf:
  %rv2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %nv2 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %slot_x = call i64 @__ada_eh_reg_slot(i64 %rv2)
  %tracked_x = icmp sge i64 %slot_x, 0
  %bad_x = and i1 %tracked_x, %strict
  br i1 %bad_x, label %refuse, label %step
val_expr:
  %rv3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %el3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep3 = load ptr, ptr %cur
  %ep3_n = getelementptr i8, ptr %ep3, i64 %el3
  store ptr %ep3_n, ptr %cur
  %slot_y = call i64 @__ada_eh_reg_slot(i64 %rv3)
  %tracked_y = icmp sge i64 %slot_y, 0
  %bad_y = and i1 %tracked_y, %strict
  br i1 %bad_y, label %refuse, label %step
args_size:
  %asz = call i64 @__ada_eh_read_uleb(ptr %cur)
  %asz_bad = icmp ne i64 %asz, 0
  br i1 %asz_bad, label %refuse, label %step
finish:
  br i1 %strict, label %strict_out, label %lax_out
lax_out:
  ret i64 0
strict_out:
  %fcr = load i64, ptr %cfa_reg
  %on_rsp = icmp eq i64 %fcr, 7
  br i1 %on_rsp, label %chk_off, label %refuse
chk_off:
  %fco = load i64, ptr %cfa_off
  %zero_off = icmp eq i64 %fco, 0
  br i1 %zero_off, label %refuse, label %chk_align
chk_align:
  %misal = and i64 %fco, 7
  %misaligned = icmp ne i64 %misal, 0
  br i1 %misaligned, label %refuse, label %chk_size
chk_size:
  %toobig = icmp ugt i64 %fco, 1048576
  br i1 %toobig, label %refuse, label %chk_ra
chk_ra:
  %fm = load i64, ptr %mask
  %ra_rule = and i64 %fm, 64
  %no_ra = icmp eq i64 %ra_rule, 0
  br i1 %no_ra, label %refuse, label %emit_out
emit_out:
  %o1 = getelementptr [10 x i64], ptr %out, i64 0, i64 1
  store i64 %fco, ptr %o1
  %ra_off_p = getelementptr [7 x i64], ptr %offs, i64 0, i64 6
  %ra_off = load i64, ptr %ra_off_p
  %o2 = getelementptr [10 x i64], ptr %out, i64 0, i64 2
  store i64 %ra_off, ptr %o2
  %saves_only = and i64 %fm, 63
  %o3 = getelementptr [10 x i64], ptr %out, i64 0, i64 3
  store i64 %saves_only, ptr %o3
  br label %emit_offs
emit_offs:
  %ei = phi i64 [ 0, %emit_out ], [ %ei_n, %emit_offs ]
  %e_src = getelementptr [7 x i64], ptr %offs, i64 0, i64 %ei
  %e_v = load i64, ptr %e_src
  %ei4 = add i64 %ei, 4
  %e_dst = getelementptr [10 x i64], ptr %out, i64 0, i64 %ei4
  store i64 %e_v, ptr %e_dst
  %ei_n = add i64 %ei, 1
  %e_done = icmp uge i64 %ei_n, 6
  br i1 %e_done, label %emitted, label %emit_offs
emitted:
  ret i64 0
refuse:
  ret i64 1
}
define linkonce_odr void @__ada_unwind_record(i64 %site, i64 %sp0) nounwind {
entry:
  %bases = alloca [3 x i64], align 8
  %meta = alloca [8 x i64], align 8
  %out = alloca [10 x i64], align 8
  %cur = alloca ptr, align 8
  %h = lshr i64 %site, 4
  %idx = and i64 %h, 15
  %row = getelementptr [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }], ptr @__ada_unwind_path, i64 0, i64 %idx
  %tag = load i64, ptr %row
  %vacant = icmp eq i64 %tag, 0
  %ours = icmp eq i64 %tag, %site
  %claimable = or i1 %vacant, %ours
  br i1 %claimable, label %check_settled, label %out_ret
check_settled:
  %state_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 1
  %st0 = load i64, ptr %state_p
  %is_never = icmp eq i64 %st0, 2
  %settled = and i1 %ours, %is_never
  br i1 %settled, label %out_ret, label %check_tired
check_tired:
  %recs_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 3
  %recs = load i64, ptr %recs_p
  %tired = icmp uge i64 %recs, 16
  br i1 %tired, label %mark_never, label %claim
claim:
  store i64 %site, ptr %row
  store i64 0, ptr %state_p
  %recs1 = add i64 %recs, 1
  store i64 %recs1, ptr %recs_p
  br label %walk
walk:
  %pc = phi i64 [ %site, %claim ], [ %ra, %stepped ]
  %sp = phi i64 [ %sp0, %claim ], [ %cfa, %stepped ]
  %i = phi i64 [ 0, %claim ], [ %i1, %stepped ]
  %deep = icmp uge i64 %i, 8
  br i1 %deep, label %mark_never, label %find
find:
  %pcm1 = sub i64 %pc, 1
  %pc_ptr = inttoptr i64 %pcm1 to ptr
  %fde = call ptr @_Unwind_Find_FDE(ptr %pc_ptr, ptr %bases)
  %nofde = icmp eq ptr %fde, null
  br i1 %nofde, label %mark_never, label %fde_head
fde_head:
  %flen32 = load i32, ptr %fde, align 1
  %fhuge = icmp eq i32 %flen32, -1
  br i1 %fhuge, label %mark_never, label %fde_head2
fde_head2:
  %flen = zext i32 %flen32 to i64
  %fde_i = ptrtoint ptr %fde to i64
  %fbody = add i64 %fde_i, 4
  %fend_i = add i64 %fbody, %flen
  %dp = getelementptr i8, ptr %fde, i64 4
  %delta32 = load i32, ptr %dp, align 1
  %isc = icmp eq i32 %delta32, 0
  br i1 %isc, label %mark_never, label %fde_head3
fde_head3:
  %delta = zext i32 %delta32 to i64
  %cie_i = sub i64 %fbody, %delta
  %cie = inttoptr i64 %cie_i to ptr
  %cst = call i64 @__ada_eh_cie_parse(ptr %cie, ptr %meta)
  %cbad = icmp ne i64 %cst, 0
  br i1 %cbad, label %mark_never, label %fde_fields
fde_fields:
  %pcb_p = getelementptr i8, ptr %fde, i64 8
  store ptr %pcb_p, ptr %cur
  %enc_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 3
  %fenc = load i64, ptr %enc_p
  %pcb = call i64 @__ada_eh_read_pointer(ptr %cur, i64 %fenc)
  %pcb0 = icmp eq i64 %pcb, 0
  br i1 %pcb0, label %mark_never, label %fde_range
fde_range:
  %low = and i64 %fenc, 15
  switch i64 %low, label %mark_never [
    i64 0, label %r8
    i64 4, label %r8
    i64 12, label %r8
    i64 3, label %r4
    i64 11, label %r4
  ]
r4:
  %rp4 = load ptr, ptr %cur
  %rv4 = load i32, ptr %rp4, align 1
  %range4 = zext i32 %rv4 to i64
  %rp4n = getelementptr i8, ptr %rp4, i64 4
  store ptr %rp4n, ptr %cur
  br label %ranged
r8:
  %rp8 = load ptr, ptr %cur
  %range8 = load i64, ptr %rp8, align 1
  %rp8n = getelementptr i8, ptr %rp8, i64 8
  store ptr %rp8n, ptr %cur
  br label %ranged
ranged:
  %range = phi i64 [ %range4, %r4 ], [ %range8, %r8 ]
  %hz_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 6
  %hz = load i64, ptr %hz_p
  %skipaug = icmp ne i64 %hz, 0
  br i1 %skipaug, label %fde_aug, label %fde_instr
fde_aug:
  %alen = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ap0 = load ptr, ptr %cur
  %ap1 = getelementptr i8, ptr %ap0, i64 %alen
  store ptr %ap1, ptr %cur
  br label %fde_instr
fde_instr:
  %fi = load ptr, ptr %cur
  %fe = inttoptr i64 %fend_i to ptr
  %ci_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  %ci_i = load i64, ptr %ci_p
  %ci = inttoptr i64 %ci_i to ptr
  %ce_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 5
  %ce_i = load i64, ptr %ce_p
  %ce = inttoptr i64 %ce_i to ptr
  %ca_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 0
  %ca = load i64, ptr %ca_p
  %da_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 1
  %da = load i64, ptr %da_p
  %rel = sub i64 %pcm1, %pcb
  %inside = icmp ult i64 %rel, %range
  br i1 %inside, label %pers_gate, label %mark_never
pers_gate:
  %pp = getelementptr [8 x i64], ptr %meta, i64 0, i64 2
  %pers = load i64, ptr %pp
  %plain = icmp eq i64 %pers, 0
  br i1 %plain, label %step_frame, label %pers_check
pers_check:
  %ours_pers = ptrtoint ptr @__ada_personality to i64
  %match = icmp eq i64 %pers, %ours_pers
  br i1 %match, label %pad_probe, label %mark_never
pad_probe:
  %key = sub i64 %pc, 1
  %kh = lshr i64 %key, 4
  %kidx = and i64 %kh, 127
  %lrow = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %kidx
  %ltag = load i64, ptr %lrow
  %lknown = icmp eq i64 %ltag, %key
  br i1 %lknown, label %pad_read, label %out_ret
pad_read:
  %lpad_p = getelementptr { i64, i64 }, ptr %lrow, i64 0, i32 1
  %lpad = load i64, ptr %lpad_p
  %passes = icmp eq i64 %lpad, 0
  br i1 %passes, label %step_frame, label %handler
handler:
  %hs = call i64 @__ada_eh_frame_rules(i64 %pcb, i64 0, ptr %ci, ptr %ce, ptr %fi, ptr %fe, i64 %ca, i64 %da, i64 1, ptr %out)
  %hbad = icmp ne i64 %hs, 0
  br i1 %hbad, label %mark_never, label %learned
learned:
  %pad_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 4
  store i64 %lpad, ptr %pad_p
  %nf_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 2
  store i64 %i, ptr %nf_p
  store i64 1, ptr %state_p
  br label %out_ret
step_frame:
  %ss = call i64 @__ada_eh_frame_rules(i64 %pcb, i64 %pcm1, ptr %ci, ptr %ce, ptr %fi, ptr %fe, i64 %ca, i64 %da, i64 0, ptr %out)
  %sbad = icmp ne i64 %ss, 0
  br i1 %sbad, label %mark_never, label %geom
geom:
  %k_p = getelementptr [10 x i64], ptr %out, i64 0, i64 1
  %k = load i64, ptr %k_p
  %kz = icmp eq i64 %k, 0
  br i1 %kz, label %mark_never, label %geom2
geom2:
  %kmis = and i64 %k, 7
  %kbad = icmp ne i64 %kmis, 0
  br i1 %kbad, label %mark_never, label %geom3
geom3:
  %ktoobig = icmp ugt i64 %k, 1048576
  br i1 %ktoobig, label %mark_never, label %geom4
geom4:
  %cfa = add i64 %sp, %k
  %rao_p = getelementptr [10 x i64], ptr %out, i64 0, i64 2
  %rao = load i64, ptr %rao_p
  %ra_at = add i64 %cfa, %rao
  %ra_ptr2 = inttoptr i64 %ra_at to ptr
  %ra = load i64, ptr %ra_ptr2
  %ra0 = icmp eq i64 %ra, 0
  br i1 %ra0, label %mark_never, label %save_rec
save_rec:
  %rec0 = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 0
  store i64 %ra, ptr %rec0
  br label %copy
copy:
  %cx = phi i64 [ 1, %save_rec ], [ %cx_n, %copy_body ]
  %cdone = icmp ugt i64 %cx, 9
  br i1 %cdone, label %stepped, label %copy_body
copy_body:
  %src = getelementptr [10 x i64], ptr %out, i64 0, i64 %cx
  %sv = load i64, ptr %src
  %dst = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 %cx
  store i64 %sv, ptr %dst
  %cx_n = add i64 %cx, 1
  br label %copy
stepped:
  %i1 = add i64 %i, 1
  br label %walk
mark_never:
  store i64 %site, ptr %row
  store i64 2, ptr %state_p
  br label %out_ret
out_ret:
  ret void
}
define linkonce_odr i64 @__ada_current_exception() nounwind willreturn {
  %idp = load ptr, ptr @__current_exception
  %exc = ptrtoint ptr %idp to i64
  ret i64 %exc
}

; ---- Exception occurrences: the message of the current one, the
;      unhandled report's layout, and Ada.Exceptions over the copies
;      an Exception_Occurrence holds ----
@__exception_message = linkonce_odr thread_local(initialexec) global [201 x i8] zeroinitializer
@.occurrence.bare = linkonce_odr constant [6 x i8] c"%s%s\0A\00", align 2
@.occurrence.inline = linkonce_odr constant [13 x i8] c"%s%s : %.*s\0A\00", align 2
@.occurrence.block = linkonce_odr constant [10 x i8] c"%s%s\0A%.*s\00", align 2
@.occurrence.unhandled = linkonce_odr constant [22 x i8] c"Unhandled exception: \00", align 2
define linkonce_odr ptr @__ada_occurrence_format(ptr %text, i64 %length) nounwind {
entry:
  %bare = icmp slt i64 %length, 1
  br i1 %bare, label %named, label %shaped
named:
  ret ptr @.occurrence.bare
shaped:
  %last_at = sub i64 %length, 1
  %last_p = getelementptr i8, ptr %text, i64 %last_at
  %last = load i8, ptr %last_p
  %block = icmp eq i8 %last, 10
  %format = select i1 %block, ptr @.occurrence.block, ptr @.occurrence.inline
  ret ptr %format
}

define linkonce_odr void @__ada_pend_text(ptr %text, i64 %length) nounwind {
entry:
  %empty = icmp slt i64 %length, 1
  br i1 %empty, label %none, label %some
none:
  store ptr null, ptr @__pending_detail
  ret void
some:
  %long = icmp sgt i64 %length, 200
  %kept = select i1 %long, i64 200, i64 %length
  call void @llvm.memmove.p0.p0.i64(ptr @__exception_message, ptr %text, i64 %kept, i1 false)
  %end = getelementptr i8, ptr @__exception_message, i64 %kept
  store i8 0, ptr %end
  store ptr @__exception_message, ptr @__pending_detail
  ret void
}

define linkonce_odr ptr @__ada_message_export() nounwind {
entry:
  %detail = load ptr, ptr @__reported_detail
  %owned = icmp eq ptr %detail, @__exception_message
  br i1 %owned, label %copy, label %shared
shared:
  ret ptr %detail
copy:
  %length = call i64 @strlen(ptr %detail)
  %room = add i64 %length, 1
  %block = call ptr @malloc(i64 %room)
  %lost = icmp eq ptr %block, null
  br i1 %lost, label %none, label %fill
none:
  ret ptr null
fill:
  call void @llvm.memcpy.p0.p0.i64(ptr %block, ptr %detail, i64 %room, i1 false)
  %address = ptrtoint ptr %block to i64
  %marked = or i64 %address, 1
  %handle = inttoptr i64 %marked to ptr
  ret ptr %handle
}

define linkonce_odr void @__ada_message_import(ptr %handle) nounwind {
entry:
  %address = ptrtoint ptr %handle to i64
  %mark = and i64 %address, 1
  %copied = icmp ne i64 %mark, 0
  br i1 %copied, label %adopt, label %share
share:
  store ptr %handle, ptr @__pending_detail
  ret void
adopt:
  %cleared = and i64 %address, -2
  %block = inttoptr i64 %cleared to ptr
  %length = call i64 @strlen(ptr %block)
  call void @__ada_pend_text(ptr %block, i64 %length)
  call void @free(ptr %block)
  ret void
}

; an aborter reads the queue before the record, and this writes them
; the other way about, so a record it reads is one whose queue it has
; already read -- and a record is only ever dereferenced after the
; unlink below finds it still queued, which is to say still alive
define linkonce_odr void @__ada_set_pending_rendezvous(ptr %self, ptr %rv, ptr %task, i8 %protected) {
entry:
  %anonymous = icmp eq ptr %self, null
  br i1 %anonymous, label %done, label %record
record:
  %prvp = getelementptr i8, ptr %self, i64 72  ; Task_Control_Block.PENDING_RENDEZVOUS
  %ptp = getelementptr i8, ptr %self, i64 136  ; Task_Control_Block.PENDING_TARGET
  %dropping = icmp eq ptr %rv, null
  br i1 %dropping, label %clear, label %fill
fill:
  %pkp = getelementptr i8, ptr %self, i64 63  ; Task_Control_Block.PENDING_PROTECTED
  store atomic i8 %protected, ptr %pkp seq_cst, align 1
  store atomic ptr %task, ptr %ptp seq_cst, align 8
  store atomic ptr %rv, ptr %prvp seq_cst, align 8
  br label %done
clear:
  store atomic ptr null, ptr %prvp seq_cst, align 8
  store atomic ptr null, ptr %ptp seq_cst, align 8
  br label %done
done:
  ret void
}

define linkonce_odr void @__ada_task_signal(ptr %tcb) nounwind {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %pp = getelementptr i8, ptr %tcb, i64 28  ; Task_Control_Block.WAKE_PARKED
  %_bump = atomicrmw add ptr %wp, i32 1 seq_cst
  call void @__ada_wake_word(ptr %wp, ptr %pp)
  ret void
}

; ---- One mutual-exclusion word, 0 free and -1 held, over a parked
;      count beside it: a task's entry queue and a protected object
;      each keep one in their own storage, and each takes it through
;      here.  A thread that holds one never asks for the runtime
;      lock: the order is always runtime lock first, own lock second
define linkonce_odr void @__ada_lock_word(ptr %lw, ptr %lp) {
entry:
  br label %try
try:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ 0, %park ]
  %b = phi i32 [ -1, %entry ], [ %budget, %again ], [ -1, %park ]
  %got = cmpxchg ptr %lw, i32 0, i32 -1 acquire monotonic
  %ok = extractvalue { i32, i1 } %got, 1
  br i1 %ok, label %out, label %busy
busy:
  %fresh = icmp slt i32 %b, 0
  br i1 %fresh, label %ask, label %have
ask:
  %asked = call i32 @__ada_spin_budget()
  br label %have
have:
  %budget = phi i32 [ %asked, %ask ], [ %b, %busy ]
  %i2 = add i32 %i, 1
  %keep = icmp ult i32 %i2, %budget
  br i1 %keep, label %again, label %park
again:
  call void @__ada_cpu_relax()
  br label %try
park:
  %held = extractvalue { i32, i1 } %got, 0
  %_w = call i32 @__ada_wait_word(ptr %lw, i32 %held, ptr %lp, i32 0, i64 9223372036854775807)
  br label %try
out:
  ret void
}

define linkonce_odr void @__ada_unlock_word(ptr %lw, ptr %lp) {
  store atomic i32 0, ptr %lw release, align 4
  call void @__ada_wake_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_task_lock(ptr %tcb) {
  %lw = getelementptr i8, ptr %tcb, i64 128  ; Task_Control_Block.RENDEZVOUS_LOCK
  %lp = getelementptr i8, ptr %tcb, i64 132  ; Task_Control_Block.RENDEZVOUS_LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_task_unlock(ptr %tcb) {
  %lw = getelementptr i8, ptr %tcb, i64 128  ; Task_Control_Block.RENDEZVOUS_LOCK
  %lp = getelementptr i8, ptr %tcb, i64 132  ; Task_Control_Block.RENDEZVOUS_LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

; ---- What a spin is worth right now: one unit of budget per online
;      core, never more than the cap, nothing at all on a uniprocessor
;      where the holder cannot be running beside us, and only a token
;      when the task threads already outnumber the cores
define linkonce_odr i32 @__ada_spin_budget() nounwind willreturn {
entry:
  %cores = load atomic i32, ptr @__ada_spin_cores monotonic, align 4
  %unknown = icmp slt i32 %cores, 1
  br i1 %unknown, label %flat, label %known
flat:
  ret i32 16384
known:
  %alone = icmp eq i32 %cores, 1
  br i1 %alone, label %cold, label %share
share:
  %threads = load atomic i32, ptr @__ada_task_threads monotonic, align 4
  %runnable = add i32 %threads, 1
  %crowded = icmp sgt i32 %runnable, %cores
  br i1 %crowded, label %token, label %room
token:
  ret i32 64
room:
  %wide = icmp sgt i32 %cores, 8
  %spread = select i1 %wide, i32 8, i32 %cores
  %budget = mul i32 %spread, 2048
  ret i32 %budget
cold:
  ret i32 0
}

define linkonce_odr ptr @__ada_self() nounwind willreturn {
entry:
  %tcb = load ptr, ptr @__self_task
  ret ptr %tcb
}

define linkonce_odr void @__ada_master_disown(ptr %rec) {
entry:
  %op = getelementptr i8, ptr %rec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %walk
walk:
  %oh = getelementptr i8, ptr %owner, i64 64  ; Task_Control_Block.OWNED_MASTER_RECORDS
  br label %loop
loop:
  %slot = phi ptr [ %oh, %walk ], [ %np, %step ]
  %node = load ptr, ptr %slot
  %end = icmp eq ptr %node, null
  br i1 %end, label %done, label %chk
chk:
  %hit = icmp eq ptr %node, %rec
  br i1 %hit, label %unlink, label %step
unlink:
  %np2 = getelementptr i8, ptr %node, i64 40  ; Master_Record.OWNER_NEXT
  %next = load ptr, ptr %np2
  store ptr %next, ptr %slot
  br label %done
step:
  %np = getelementptr i8, ptr %node, i64 40  ; Master_Record.OWNER_NEXT
  br label %loop
done:
  ret void
}

define linkonce_odr void @__ada_all_tasks_unlink(ptr %tcb) {
entry:
  %nxp = getelementptr i8, ptr %tcb, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  br label %restart
restart:
  %head = load atomic ptr, ptr @__all_tasks acquire, align 8
  %ishead = icmp eq ptr %head, %tcb
  br i1 %ishead, label %pophead, label %walkstart
pophead:
  %nx = load ptr, ptr %nxp
  %swap = cmpxchg ptr @__all_tasks, ptr %tcb, ptr %nx acq_rel monotonic
  %won = extractvalue { ptr, i1 } %swap, 1
  br i1 %won, label %out, label %restart  ; a push made this interior
walkstart:
  %none = icmp eq ptr %head, null
  br i1 %none, label %out, label %walk
walk:
  %prev = phi ptr [ %head, %walkstart ], [ %cur, %step ]
  %pnp = getelementptr i8, ptr %prev, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %cur = load ptr, ptr %pnp
  %atend = icmp eq ptr %cur, null
  br i1 %atend, label %out, label %chk
chk:
  %hit = icmp eq ptr %cur, %tcb
  br i1 %hit, label %unlink, label %step
step:
  br label %walk
unlink:
  %nx2 = load ptr, ptr %nxp
  store ptr %nx2, ptr %pnp
  br label %out
out:
  ret void
}

define linkonce_odr void @__ada_master_release(ptr %rec) {
entry:
  call void @__ada_rt_lock()
  call void @__ada_master_disown(ptr %rec)
  %headp = getelementptr i8, ptr %rec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load ptr, ptr %headp
  %rp = getelementptr i8, ptr %rec, i64 49  ; Master_Record.RECLAIM_DEPENDENTS
  %rd = load i8, ptr %rp
  %reclaim = icmp ne i8 %rd, 0
  br i1 %reclaim, label %uloop, label %keep
keep:
  call void @__ada_rt_unlock()
  br label %pop
uloop:
  %ut = phi ptr [ %head, %entry ], [ %unext, %ubody ]
  %uend = icmp eq ptr %ut, null
  br i1 %uend, label %unlocked, label %ubody
ubody:
  call void @__ada_all_tasks_unlink(ptr %ut)
  %unp = getelementptr i8, ptr %ut, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %unext = load ptr, ptr %unp
  br label %uloop
unlocked:
  call void @__ada_rt_unlock()
  br label %floop
floop:
  %ft = phi ptr [ %head, %unlocked ], [ %fnext, %fbody ]
  %fend = icmp eq ptr %ft, null
  br i1 %fend, label %pop, label %fbody
fbody:
  %fnp = getelementptr i8, ptr %ft, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %fnext = load ptr, ptr %fnp
  %fdp = getelementptr i8, ptr %ft, i64 144  ; Task_Control_Block.DISCRIMINANT_BLOCK
  %fdb = load ptr, ptr %fdp
  call void @free(ptr %fdb)
  %fal = getelementptr i8, ptr %ft, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %ffh = load ptr, ptr @__tcb_free
  store ptr %ffh, ptr %fal  ; RM 9.4: dies with its master, block reused
  store ptr %ft, ptr @__tcb_free
  br label %floop
pop:
  %pp = getelementptr i8, ptr %rec, i64 8  ; Master_Record.ENCLOSING_MASTER
  %prev = load ptr, ptr %pp
  store ptr %prev, ptr @__master_chain
  %flh = load ptr, ptr @__master_free
  store ptr %flh, ptr %pp  ; freelist threads the enclosing link
  store ptr %rec, ptr @__master_free
  ret void
}

; the dependents of a master re-test their terminate condition when
; the master's state moves: at its completion, and when its awake
; count reaches zero
define linkonce_odr void @__ada_master_signal_dependents(ptr %rec) {
entry:
  %hp = getelementptr i8, ptr %rec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load atomic ptr, ptr %hp acquire, align 8
  br label %loop
loop:
  %dep = phi ptr [ %head, %entry ], [ %next, %body ]
  %end = icmp eq ptr %dep, null
  br i1 %end, label %out, label %body
body:
  call void @__ada_task_signal(ptr %dep)
  %np = getelementptr i8, ptr %dep, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %next = load ptr, ptr %np
  br label %loop
out:
  ret void
}

define linkonce_odr void @__ada_master_complete(ptr %rec) {
entry:
  call void @__ada_rt_lock()
  %fp = getelementptr i8, ptr %rec, i64 48  ; Master_Record.DONE
  store i8 1, ptr %fp
  call void @__ada_master_signal_dependents(ptr %rec)
  call void @__ada_rt_unlock()
  ret void
}

define linkonce_odr void @__ada_unpassify(ptr %tcb) {
entry:
  %pp = getelementptr i8, ptr %tcb, i64 60  ; Task_Control_Block.PASSIVE
  %p = load i8, ptr %pp
  %notp = icmp eq i8 %p, 0
  br i1 %notp, label %done, label %wake
wake:
  store i8 0, ptr %pp  ; awake again
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %mrec = load ptr, ptr %mp
  %nom = icmp eq ptr %mrec, null
  br i1 %nom, label %done, label %inc
inc:
  %ap = getelementptr i8, ptr %mrec, i64 24  ; Master_Record.AWAKE_COUNT
  %_a = atomicrmw add ptr %ap, i64 1 monotonic
  %op = getelementptr i8, ptr %mrec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %up
up:
  call void @__ada_unpassify(ptr %owner)
  br label %done
done:
  ret void
}

define linkonce_odr ptr @__ada_master_current() {
entry:
  %rec = load ptr, ptr @__master_chain
  ret ptr %rec
}

define linkonce_odr void @__ada_master_unwind(ptr %saved) {
entry:
  br label %check
check:
  %cur = call ptr @__ada_master_current()
  %atsaved = icmp eq ptr %cur, %saved
  br i1 %atsaved, label %done, label %chknull
chknull:
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %done, label %flag
flag:
  call void @__ada_master_complete(ptr %cur)  ; master complete (unwind)
  br label %complete_pass
complete_pass:
  call void @__ada_rt_lock()
  %headp = getelementptr i8, ptr %cur, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load ptr, ptr %headp
  br label %cloop
cloop:
  %ctcb = phi ptr [ %head, %complete_pass ], [ %cnext, %cstep ]
  %cdone = icmp eq ptr %ctcb, null
  br i1 %cdone, label %join_pass, label %cbody
cbody:
  %ctid_slot = getelementptr i8, ptr %ctcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %ctid = load ptr, ptr %ctid_slot
  %unactivated = icmp eq ptr %ctid, null
  br i1 %unactivated, label %cmark, label %cstep
cmark:
  call void @__ada_task_complete(ptr %ctcb, i8 1)  ; completed without activation, hence terminated
  br label %cstep
cstep:
  %cnp = getelementptr i8, ptr %ctcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %cnext = load ptr, ptr %cnp
  br label %cloop
join_pass:
  call void @__ada_rt_unlock()
  br label %jloop
jloop:
  %jtcb = phi ptr [ %head, %join_pass ], [ %jnext, %jbody ]
  %jdone = icmp eq ptr %jtcb, null
  br i1 %jdone, label %pop, label %jbody
jbody:
  call void @__ada_task_join(ptr %jtcb)
  %jnp = getelementptr i8, ptr %jtcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %jnext = load ptr, ptr %jnp
  br label %jloop
pop:
  call void @__ada_master_release(ptr %cur)
  br label %check
done:
  ret void
}

define linkonce_odr void @__ada_task_join(ptr %tcb) {
entry:
  %n = icmp eq ptr %tcb, null
  br i1 %n, label %done, label %chk
chk:
  %tid_slot = getelementptr i8, ptr %tcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %peek = load ptr, ptr %tid_slot
  %pn = icmp eq ptr %peek, null
  br i1 %pn, label %done, label %claim
claim:
  call void @__ada_rt_lock()
  %tid = load ptr, ptr %tid_slot
  store ptr null, ptr %tid_slot  ; claimed
  call void @__ada_rt_unlock()
  %tn = icmp eq ptr %tid, null
  br i1 %tn, label %done, label %join
join:
  %_thdn = atomicrmw sub ptr @__ada_task_threads, i32 1 monotonic
  call void @__ada_rt_thread_join(ptr %tid)
  br label %done
done:
  ret void
}

define linkonce_odr i8 @__ada_queue_unlink(ptr %qhp, ptr %rv) {
entry:
  %head0 = load ptr, ptr %qhp
  br label %wl
wl:
  %cur = phi ptr [ %head0, %entry ], [ %nx, %adv ]
  %prev = phi ptr [ null, %entry ], [ %cur, %adv ]
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %notfound, label %chk
chk:
  %ismatch = icmp eq ptr %cur, %rv
  br i1 %ismatch, label %remove, label %adv
adv:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %nx = load ptr, ptr %nxp
  br label %wl
remove:
  %curnxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %curnx = load ptr, ptr %curnxp
  %ph = icmp eq ptr %prev, null
  br i1 %ph, label %rmhead, label %rmmid
rmhead:
  store atomic ptr %curnx, ptr %qhp monotonic, align 8
  br label %found
rmmid:
  %prevnxp = getelementptr i8, ptr %prev, i64 32  ; Rendezvous_Record.NEXT
  store ptr %curnx, ptr %prevnxp
  br label %found
found:
  ret i8 1
notfound:
  ret i8 0
}

define linkonce_odr i1 @__ada_caller_abandoned(ptr %self) {
entry:
  %anonymous = icmp eq ptr %self, null
  br i1 %anonymous, label %no, label %ask
ask:
  %apf = getelementptr i8, ptr %self, i64 61  ; Task_Control_Block.ABORT_PENDING
  %ap = load i8, ptr %apf
  %ab = icmp ne i8 %ap, 0
  ret i1 %ab
no:
  ret i1 false
}

define linkonce_odr i1 @__ada_task_dead(ptr %tcb) {
entry:
  %c = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  %cv = load i8, ptr %c
  %t = getelementptr i8, ptr %tcb, i64 58  ; Task_Control_Block.TERMINATED
  %tv = load i8, ptr %t
  %a = getelementptr i8, ptr %tcb, i64 61  ; Task_Control_Block.ABORT_PENDING
  %av = load i8, ptr %a
  %o1 = or i8 %cv, %tv
  %over = icmp ne i8 %o1, 0
  %abnormal = icmp eq i8 %av, 1
  %r = or i1 %over, %abnormal
  ret i1 %r
}

define linkonce_odr i8 @__ada_open_entry(ptr %self, i64 %entry_idx) {
entry:
  %olp = getelementptr i8, ptr %self, i64 80  ; Task_Control_Block.OPEN_ENTRY_LIST
  %ol = load ptr, ptr %olp
  %noset = icmp eq ptr %ol, null
  br i1 %noset, label %none, label %init
init:
  %cnt = load i64, ptr %ol  ; the open-entry list counts itself first
  br label %wl
wl:
  %i = phi i64 [ 0, %init ], [ %i1, %adv ]
  %more = icmp slt i64 %i, %cnt
  br i1 %more, label %chk, label %none
chk:
  %i1 = add i64 %i, 1
  %ep = getelementptr i64, ptr %ol, i64 %i1
  %ev = load i64, ptr %ep
  %m = icmp eq i64 %ev, %entry_idx
  br i1 %m, label %found, label %adv
adv:
  br label %wl
found:
  ret i8 1
none:
  ret i8 0
}

; ---- Protected objects (RM 9.4/9.5): one lock word per object, a
;      shared read lock for functions, one arrival-ordered entry queue
;      and a static per-type table of barrier/body pairs
define linkonce_odr void @__ada_prot_init(ptr %po, ptr %frame, ptr %table) nounwind {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  store i32 0, ptr %lw
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  store i32 0, ptr %lp
  %sp = getelementptr i8, ptr %po, i64 8  ; Protected_Header.OBJECT
  store ptr %po, ptr %sp
  %fp = getelementptr i8, ptr %po, i64 16  ; Protected_Header.PARENT_FRAME
  store ptr %frame, ptr %fp
  %tp = getelementptr i8, ptr %po, i64 24  ; Protected_Header.ENTRY_TABLE
  store ptr %table, ptr %tp
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  store ptr null, ptr %qp
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  store i8 0, ptr %dp
  ret void
}

; the lock word is 0 free, -1 held exclusively, n > 0 with n readers
define linkonce_odr void @__ada_prot_lock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_prot_unlock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

; RM 9.5.3: every queued caller of every entry of the object is
; completed with the identity given, in arrival order
define linkonce_odr void @__ada_prot_release(ptr %po, i64 %eid) {
entry:
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  br label %loop
loop:
  %cur = load ptr, ptr %qp
  %done = icmp eq ptr %cur, null
  br i1 %done, label %out, label %rel
rel:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %nx = load ptr, ptr %nxp
  store ptr %nx, ptr %qp
  %ep = getelementptr i8, ptr %cur, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %eid, ptr %ep
  %cp = getelementptr i8, ptr %cur, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %cur, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  br label %loop
out:
  ret void
}

; RM 9.5.3(13): the service loop closes a protected action.  It walks
; the queue in arrival order, runs the first call whose barrier is
; open, and starts again -- so a body that opens another barrier is
; served in the same action -- until no queued call has an open
; barrier.  The lock is held on entry and released before the return.
define linkonce_odr void @__ada_prot_service(ptr %po) {
  call void @__ada_prot_serve(ptr %po)
  call void @__ada_prot_unlock(ptr %po)
  call void @__ada_requeue_drain()
  ret void
}

; the pass itself, which leaves the lock held
define linkonce_odr void @__ada_prot_serve(ptr %po) {
entry:
  %err = alloca i64, align 8
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  %tp = getelementptr i8, ptr %po, i64 24  ; Protected_Header.ENTRY_TABLE
  %fp = getelementptr i8, ptr %po, i64 16  ; Protected_Header.PARENT_FRAME
  %table = load ptr, ptr %tp
  %frame = load ptr, ptr %fp
  %notable = icmp eq ptr %table, null
  br i1 %notable, label %release, label %restart
restart:
  store i64 0, ptr %err
  br label %walk
walk:
  %linkp = phi ptr [ %qp, %restart ], [ %nxp, %skip ]
  %cur = load ptr, ptr %linkp
  %end = icmp eq ptr %cur, null
  br i1 %end, label %release, label %test
test:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %ip = getelementptr i8, ptr %cur, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %idx = load i64, ptr %ip
  %slot = sdiv i64 %idx, 1000
  %bp = getelementptr { ptr, ptr }, ptr %table, i64 %slot, i32 0
  %barrier = load ptr, ptr %bp
  %open = call i1 %barrier(ptr %frame, ptr %po, i64 %idx, ptr %err)
  %eid = load i64, ptr %err
  %raised = icmp ne i64 %eid, 0
  br i1 %raised, label %barrier_raised, label %chosen
chosen:
  br i1 %open, label %serve, label %skip
skip:
  br label %walk
serve:
  %nx = load ptr, ptr %nxp
  store ptr %nx, ptr %linkp
  %ep = getelementptr { ptr, ptr }, ptr %table, i64 %slot, i32 1
  %body = load ptr, ptr %ep
  %_ran = call ptr %body(ptr %frame, ptr %po, i64 %idx, ptr %cur)
; RM 9.5.4: a body that requeued its caller hands the record back, and
; the call is not complete -- it is queued again, under its new index
  %moved = icmp ne ptr %_ran, null
  br i1 %moved, label %restart, label %complete
complete:
  %cp = getelementptr i8, ptr %cur, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %cur, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  br label %restart
; RM 9.5.3(7): an exception in a barrier gives Program_Error to every
; caller queued on the object, the one that triggered this pass first
barrier_raised:
  %pe = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_prot_release(ptr %po, i64 %pe)
  br label %release
release:
  ret void
}

; one entry call for the plain, conditional and timed forms (RM 9.5.3,
; 9.7.2, 9.7.3): the deadline is 0, never, or the moment a timed call
; gives up.  The call is queued and the service pass the queueing
; starts serves it when its barrier is open -- on the caller's own
; thread, with no context switch at all.  What differs is what happens
; when that pass leaves it queued: the conditional form withdraws it
; at once, the timed form at the deadline, and the plain form waits.
; Withdrawal retakes the object's lock, so a body that is being run
; for this call has already stored the completion word by then and
; the call counts as accepted.  The result is 1 when the body ran and
; 0 when the call was withdrawn
define linkonce_odr i8 @__ada_prot_entry_call(ptr %po, i64 %idx, ptr %params, i64 %deadline) {
entry:
  %self = call ptr @__ada_self()
  %rv = alloca i8, i64 80, align 8
  call void @__ada_rv_init(ptr %rv, ptr %po, i64 %idx, ptr %params)
  %rtkp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  store i8 1, ptr %rtkp
  %rdlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  store i64 %deadline, ptr %rdlp
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  %xp = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  call void @__ada_prot_lock(ptr %po)
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  %gone = load i8, ptr %dp
  %dead = icmp ne i8 %gone, 0
  br i1 %dead, label %finalized, label %queue
finalized:
  call void @__ada_prot_unlock(ptr %po)
  %peid = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %peid)
  unreachable
queue:
  call void @__ada_queue_append(ptr %qp, ptr %rv)
  call void @__ada_prot_service(ptr %po)
  %state = load atomic i32, ptr %cp acquire, align 4
  %ran = icmp ne i32 %state, 0
  br i1 %ran, label %taken, label %pending
pending:
  %conditional = icmp eq i64 %deadline, 0
  br i1 %conditional, label %withdraw, label %wait
; RM 9.10: while it waits the call is pending on the object, so the
;   caller's aborter withdraws it and marks the record; an abort marked
;   before the slot was filled is answered by the recall below
wait:
  call void @__ada_register_pending(ptr %self, ptr %rv)
  %spurned = call i1 @__ada_caller_abandoned(ptr %self)
  br i1 %spurned, label %withdraw, label %park
park:
  %qbudget = call i32 @__ada_spin_budget()
  %expired = call i32 @__ada_wait_word(ptr %cp, i32 0, ptr %wp, i32 %qbudget, i64 %deadline)
  %late = icmp ne i32 %expired, 0
  br i1 %late, label %withdraw, label %taken
withdraw:
  %removed = call i8 @__ada_rv_withdraw(ptr %rv)
  %cancelled = icmp ne i8 %removed, 0
  br i1 %cancelled, label %withdrawn, label %served
; a call no longer on the object's queue was taken, or requeued to
;   another entry that has yet to complete it
served:
  %_sw = call i32 @__ada_wait_word(ptr %cp, i32 0, ptr %wp, i32 0, i64 9223372036854775807)
  br label %taken
withdrawn:
  call void @__ada_set_pending_rendezvous(ptr %self, ptr null, ptr %po, i8 1)
  ret i8 0
taken:
  call void @__ada_set_pending_rendezvous(ptr %self, ptr null, ptr %po, i8 1)
  %outcome = load atomic i32, ptr %cp acquire, align 4
  %recalled = icmp eq i32 %outcome, 2
  br i1 %recalled, label %spurned_out, label %complete
spurned_out:
  ret i8 0
complete:
  %eid = load i64, ptr %xp
  %raised = icmp ne i64 %eid, 0
  br i1 %raised, label %reraise, label %out
reraise:
  %eid_mp = getelementptr i8, ptr %rv, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  %eid_m = load ptr, ptr %eid_mp
  call void @__ada_message_import(ptr %eid_m)
  call void @__ada_raise(i64 %eid)
  unreachable
out:
  ret i8 1
}

; E'COUNT: the calls queued on entry %idx, counted under the lock the
; protected action already holds
define linkonce_odr i32 @__ada_prot_count(ptr %po, i64 %idx) {
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  %n = call i32 @__ada_queue_count(ptr %qp, i64 %idx)
  ret i32 %n
}

; RM 9.4(20): finalizing an object with queued callers gives each of
; them Program_Error, and every later call raises it at once
define linkonce_odr void @__ada_prot_finalize(ptr %po) {
  call void @__ada_prot_lock(ptr %po)
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  store i8 1, ptr %dp
  %pe = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_prot_release(ptr %po, i64 %pe)
  call void @__ada_prot_unlock(ptr %po)
  ret void
}

; RM 9.5.4: a requeue hands the call -- its record and its parameter
; block -- to another entry, and the caller goes on waiting on the
; record until that entry completes it.  A call requeued out of a
; protected action waits on the thread that ran it until the action's
; lock is released, so no other object is locked inside an action
@__requeued_to_protected = linkonce_odr thread_local(initialexec) global ptr null
@__requeued_to_tasks = linkonce_odr thread_local(initialexec) global ptr null

; the record names the server it is queued on and how that server
; locks its queue; whether the caller may still withdraw it is
; written with them
define linkonce_odr void @__ada_requeue_aim(ptr %rv, ptr %target, i64 %idx, i8 %kind, i8 %abort) nounwind {
  %ip = getelementptr i8, ptr %rv, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  store i64 %idx, ptr %ip
  %np = getelementptr i8, ptr %rv, i64 32  ; Rendezvous_Record.NEXT
  store ptr null, ptr %np
  %kp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  store atomic i8 %kind, ptr %kp seq_cst, align 1
  %cp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  store atomic i8 %abort, ptr %cp seq_cst, align 1
  %rqp = getelementptr i8, ptr %rv, i64 74  ; Rendezvous_Record.REQUEUED
  store atomic i8 1, ptr %rqp seq_cst, align 1
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  store atomic ptr %target, ptr %tp seq_cst, align 8
  ret void
}

; the caller's aborter finds the call through the caller's pending
; target: the target is cleared first and written last, so a reader
; that sees it unchanged across the kind has a matching pair.  A call
; requeued without abort is no longer pending on anything an abort can
; withdraw it from
define linkonce_odr void @__ada_requeue_publish(ptr %rv, ptr %target, i8 %kind, i8 %abort) nounwind {
entry:
  %callp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = load ptr, ptr %callp
  %anonymous = icmp eq ptr %caller, null
  br i1 %anonymous, label %done, label %clear
clear:
  %ptp = getelementptr i8, ptr %caller, i64 136  ; Task_Control_Block.PENDING_TARGET
  store atomic ptr null, ptr %ptp seq_cst, align 8
  %settled = icmp eq i8 %abort, 0
  br i1 %settled, label %done, label %name
name:
  %pkp = getelementptr i8, ptr %caller, i64 63  ; Task_Control_Block.PENDING_PROTECTED
  store atomic i8 %kind, ptr %pkp seq_cst, align 1
  store atomic ptr %target, ptr %ptp seq_cst, align 8
  br label %done
done:
  ret void
}

; RM 9.5.4(13-14): a call requeued with abort is cancelled when its
; caller has been aborted, and keeps the expiration time of its timed
; or conditional call, which may already have passed
define linkonce_odr i1 @__ada_requeue_aborted(ptr %caller, i8 %abort) {
entry:
  %willing = icmp ne i8 %abort, 0
  br i1 %willing, label %ask, label %no
ask:
  %gone = call i1 @__ada_caller_abandoned(ptr %caller)
  ret i1 %gone
no:
  ret i1 false
}

define linkonce_odr i1 @__ada_requeue_late(i64 %deadline, i8 %abort) {
entry:
  %willing = icmp ne i8 %abort, 0
  %timed = icmp ne i64 %deadline, 9223372036854775807
  %both = and i1 %willing, %timed
  br i1 %both, label %clock, label %no
clock:
  %now = call i64 @__ada_rt_now_us()
  %past = icmp sge i64 %now, %deadline
  ret i1 %past
no:
  ret i1 false
}

define linkonce_odr void @__ada_requeue_cancel(ptr %rv) {
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 2, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  ret void
}

; a caller withdraws its call from wherever the call is queued now:
; it locks the server the record names and reads the record again,
; and when a requeue moved the call meanwhile it follows it.  A call
; requeued without abort, or one being served, stays
define linkonce_odr i8 @__ada_rv_withdraw(ptr %rv) {
entry:
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  %kp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  br label %look
look:
  %can = load atomic i8, ptr %canp seq_cst, align 1
  %settled = icmp eq i8 %can, 0
  br i1 %settled, label %kept, label %where
where:
  %tgt = load atomic ptr, ptr %tp seq_cst, align 8
  %kind = load atomic i8, ptr %kp seq_cst, align 1
  %object = icmp ne i8 %kind, 0
  br i1 %object, label %lock_object, label %lock_task
lock_task:
  call void @__ada_task_lock(ptr %tgt)
  %tqhp = getelementptr i8, ptr %tgt, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  br label %held
lock_object:
  call void @__ada_prot_lock(ptr %tgt)
  %pqhp = getelementptr i8, ptr %tgt, i64 32  ; Protected_Header.QUEUE_HEAD
  br label %held
held:
  %qhp = phi ptr [ %tqhp, %lock_task ], [ %pqhp, %lock_object ]
  %tgt2 = load atomic ptr, ptr %tp seq_cst, align 8
  %kind2 = load atomic i8, ptr %kp seq_cst, align 1
  %can2 = load atomic i8, ptr %canp seq_cst, align 1
  %same_target = icmp eq ptr %tgt2, %tgt
  %same_kind = icmp eq i8 %kind2, %kind
  %same = and i1 %same_target, %same_kind
  %still = icmp ne i8 %can2, 0
  %pullable = and i1 %same, %still
  br i1 %pullable, label %pull, label %let_go
pull:
  %rm = call i8 @__ada_queue_unlink(ptr %qhp, ptr %rv)
  br label %let_go
let_go:
  %found = phi i8 [ 0, %held ], [ %rm, %pull ]
  br i1 %object, label %unlock_object, label %unlock_task
unlock_object:
  call void @__ada_prot_unlock(ptr %tgt)
  br label %judge
unlock_task:
  call void @__ada_task_unlock(ptr %tgt)
  br label %judge
judge:
  br i1 %same, label %answer, label %look
answer:
  ret i8 %found
kept:
  ret i8 0
}

; the pending slot a protected call fills names where the call is now,
; read again until a requeue no longer moves it underneath
define linkonce_odr void @__ada_register_pending(ptr %self, ptr %rv) {
entry:
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  %kp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  br label %read
read:
  %can = load atomic i8, ptr %canp seq_cst, align 1
  %tgt = load atomic ptr, ptr %tp seq_cst, align 8
  %kind = load atomic i8, ptr %kp seq_cst, align 1
  %settled = icmp eq i8 %can, 0
  %slot = select i1 %settled, ptr null, ptr %rv
  call void @__ada_set_pending_rendezvous(ptr %self, ptr %slot, ptr %tgt, i8 %kind)
  %can2 = load atomic i8, ptr %canp seq_cst, align 1
  %tgt2 = load atomic ptr, ptr %tp seq_cst, align 8
  %kind2 = load atomic i8, ptr %kp seq_cst, align 1
  %same_can = icmp eq i8 %can2, %can
  %same_target = icmp eq ptr %tgt2, %tgt
  %same_kind = icmp eq i8 %kind2, %kind
  %same_place = and i1 %same_target, %same_kind
  %same = and i1 %same_place, %same_can
  br i1 %same, label %done, label %read
done:
  ret void
}

; the call joins the task's queue; a task that can no longer accept it
; completes it at once with Tasking_Error for the caller.  A call
; requeued with abort whose caller has been aborted, or whose deadline
; has passed while the task does not offer the entry, is withdrawn
define linkonce_odr void @__ada_requeue_on_task(ptr %task, ptr %rv, i64 %idx, i8 %abort) {
entry:
  %qhp = getelementptr i8, ptr %task, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  call void @__ada_task_lock(ptr %task)
  %dead = call i1 @__ada_task_dead(ptr %task)
  br i1 %dead, label %refused, label %queue
refused:
  call void @__ada_task_unlock(ptr %task)
  %te = ptrtoint ptr @__exc.tasking_error to i64
  %ep = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %ep
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  ret void
queue:
  call void @__ada_requeue_aim(ptr %rv, ptr %task, i64 %idx, i8 0, i8 %abort)
  call void @__ada_queue_append(ptr %qhp, ptr %rv)
  call void @__ada_requeue_publish(ptr %rv, ptr %task, i8 0, i8 %abort)
  %callp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = load ptr, ptr %callp
  %aborted = call i1 @__ada_requeue_aborted(ptr %caller, i8 %abort)
  br i1 %aborted, label %pull, label %timing
timing:
  %dlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  %deadline = load i64, ptr %dlp
  %late = call i1 @__ada_requeue_late(i64 %deadline, i8 %abort)
  br i1 %late, label %offered, label %keep
offered:
  %wep = getelementptr i8, ptr %task, i64 48  ; Task_Control_Block.ACCEPTING_ENTRY_INDEX
  %we = load i64, ptr %wep
  %bare = icmp eq i64 %we, %idx
  br i1 %bare, label %keep, label %selective
selective:
  %sel = icmp eq i64 %we, -2
  br i1 %sel, label %open, label %pull
open:
  %oc = call i8 @__ada_open_entry(ptr %task, i64 %idx)
  %opened = icmp ne i8 %oc, 0
  br i1 %opened, label %keep, label %pull
pull:
  %_rm = call i8 @__ada_queue_unlink(ptr %qhp, ptr %rv)
  call void @__ada_task_unlock(ptr %task)
  call void @__ada_requeue_cancel(ptr %rv)
  ret void
keep:
  call void @__ada_task_unlock(ptr %task)
  %pasp = getelementptr i8, ptr %task, i64 60  ; Task_Control_Block.PASSIVE
  %pas = load atomic i8, ptr %pasp seq_cst, align 1
  %dozing = icmp ne i8 %pas, 0
  br i1 %dozing, label %rouse, label %signal
rouse:
  call void @__ada_rt_lock()
  call void @__ada_unpassify(ptr %task)
  call void @__ada_rt_unlock()
  br label %signal
signal:
  call void @__ada_task_signal(ptr %task)
  ret void
}

; the call joins the object's queue and the object is served at once,
; as for a call; a finalized object gives the caller Program_Error.
; What the record says of its caller is read while the call is still
; queued, since a pass that completes it lets the caller return
define linkonce_odr void @__ada_requeue_on_protected(ptr %po, ptr %rv, i64 %idx, i8 %abort) {
entry:
  call void @__ada_prot_lock(ptr %po)
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  %gone = load i8, ptr %dp
  %dead = icmp ne i8 %gone, 0
  br i1 %dead, label %refused, label %queue
refused:
  call void @__ada_prot_unlock(ptr %po)
  %pe = ptrtoint ptr @__exc.program_error to i64
  %ep = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %pe, ptr %ep
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  ret void
queue:
  call void @__ada_requeue_aim(ptr %rv, ptr %po, i64 %idx, i8 1, i8 %abort)
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  call void @__ada_queue_append(ptr %qp, ptr %rv)
  call void @__ada_requeue_publish(ptr %rv, ptr %po, i8 1, i8 %abort)
  %callp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = load ptr, ptr %callp
  %dlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  %deadline = load i64, ptr %dlp
  call void @__ada_prot_serve(ptr %po)
  %aborted = call i1 @__ada_requeue_aborted(ptr %caller, i8 %abort)
  %late = call i1 @__ada_requeue_late(i64 %deadline, i8 %abort)
  %quit = or i1 %aborted, %late
  br i1 %quit, label %pull, label %release
pull:
  %rm = call i8 @__ada_queue_unlink(ptr %qp, ptr %rv)
  %was = icmp ne i8 %rm, 0
  br i1 %was, label %cancel, label %release
cancel:
  call void @__ada_prot_unlock(ptr %po)
  call void @__ada_requeue_cancel(ptr %rv)
  call void @__ada_requeue_drain()
  ret void
release:
  call void @__ada_prot_unlock(ptr %po)
  call void @__ada_requeue_drain()
  ret void
}

; run when a protected action's lock has been released: every call it
; requeued elsewhere joins its new queue now
define linkonce_odr void @__ada_requeue_drain() {
entry:
  br label %objects
objects:
  %p = load ptr, ptr @__requeued_to_protected
  %pnone = icmp eq ptr %p, null
  br i1 %pnone, label %tasks, label %pmove
pmove:
  %pnp = getelementptr i8, ptr %p, i64 32  ; Rendezvous_Record.NEXT
  %pnext = load ptr, ptr %pnp
  store ptr %pnext, ptr @__requeued_to_protected
  %ptp = getelementptr i8, ptr %p, i64 0  ; Rendezvous_Record.TARGET_TASK
  %po = load ptr, ptr %ptp
  %pip = getelementptr i8, ptr %p, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %pidx = load i64, ptr %pip
  %pcp = getelementptr i8, ptr %p, i64 73  ; Rendezvous_Record.CANCELLABLE
  %pabort = load i8, ptr %pcp
  call void @__ada_requeue_on_protected(ptr %po, ptr %p, i64 %pidx, i8 %pabort)
  br label %objects
tasks:
  %t = load ptr, ptr @__requeued_to_tasks
  %tnone = icmp eq ptr %t, null
  br i1 %tnone, label %done, label %tmove
tmove:
  %tnp = getelementptr i8, ptr %t, i64 32  ; Rendezvous_Record.NEXT
  %tnext = load ptr, ptr %tnp
  store ptr %tnext, ptr @__requeued_to_tasks
  %ttp = getelementptr i8, ptr %t, i64 0  ; Rendezvous_Record.TARGET_TASK
  %task = load ptr, ptr %ttp
  %tip = getelementptr i8, ptr %t, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %tidx = load i64, ptr %tip
  %tcp = getelementptr i8, ptr %t, i64 73  ; Rendezvous_Record.CANCELLABLE
  %tabort = load i8, ptr %tcp
  call void @__ada_requeue_on_task(ptr %task, ptr %t, i64 %tidx, i8 %tabort)
  br label %objects
done:
  ret void
}

; Exception identity globals
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__metrics__invalid_metric = linkonce_odr constant [31 x i8] c"SPARROW.METRICS.INVALID_METRIC\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"



; External Ada subprogram declarations
declare i8 @sparrow__os__has_variable_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__os__variable_s2676459095({ptr, ptr}, {ptr, ptr})
declare i32 @sparrow__os__processor_count_s2162345698()
declare {ptr, ptr} @sparrow__os__error_message_s4000210170(i32)
declare void @sparrow__os__write_error_s2428157781({ptr, ptr})
declare void @sparrow__os__quit_s2701081346(i32)
declare i8 @sparrow__os__exists_s3862502820({ptr, ptr})
declare i8 @sparrow__os__is_directory_s3862502820({ptr, ptr})
declare i8 @sparrow__os__is_file_s3862502820({ptr, ptr})
declare i64 @sparrow__os__size_s3864825756({ptr, ptr})
declare i64 @sparrow__os__modified_s3864825756({ptr, ptr})
declare {ptr, ptr} @sparrow__os__compose_s2676459095({ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__os__rename_s3429916118({ptr, ptr}, {ptr, ptr})
declare void @sparrow__os__delete_file_s2428157781({ptr, ptr})
declare void @sparrow__os__create_path_s2428157781({ptr, ptr})
declare {ptr, ptr} @sparrow__os__file_names_s2511072277({ptr, ptr})
declare i32 @sparrow__os__read_part_s4114207478({ptr, ptr}, i64, i64, i32)
declare void @sparrow__os__copy_file_s4156967407({ptr, ptr}, {ptr, ptr})
@sparrow__os__no_file = external global ptr
declare i32 @sparrow__os__create_file_s2476084859({ptr, ptr})
declare i8 @sparrow__os__is_open_s3577344920(ptr nonnull readonly dereferenceable(4))
declare void @sparrow__os__write_file_s4245399271(ptr nonnull readonly dereferenceable(4), {ptr, ptr})
declare void @sparrow__os__close_file_s2526518331(ptr nonnull dereferenceable(4))
declare i64 @sparrow__os__monotonic_s2385909576()
declare i64 @sparrow__os__unix_nanoseconds_s2187272380()
declare i64 @sparrow__os__unix_seconds_s2187272380()
declare i64 @sparrow__os__fetch_add_s2506649125(ptr, i64, i32, i32)
declare void @sparrow__os__add_s2912189042(ptr, i64, i32, i32)
declare void @sparrow__os__store_s2912189042(ptr, i64, i32, i32)
declare i64 @sparrow__os__load_s2570083880(ptr, i32, i32)
declare i8 @sparrow__http__requests__verb_s3552537293(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__path_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__query_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_header_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_content_type_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__content_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare i8 @sparrow__http__requests__body_streamed_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare i32 @sparrow__http__requests__json_nodes_s2351373030(ptr nonnull readonly dereferenceable(1651))
declare i32 @sparrow__http__requests__json_text_s4013837098(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__parse_json_s2794339464(ptr nonnull readonly dereferenceable(1651), ptr nonnull, ptr nonnull readonly dereferenceable(1))
declare {ptr, ptr} @sparrow__http__requests__parameter_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__query_value_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_query_value_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__cookie_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__parameter_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__query_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, i64)
declare i64 @sparrow__http__requests__integer_query_s3061895435(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, i64)
declare ptr @sparrow__http__requests__context_s4248556584(ptr nonnull readonly dereferenceable(1651))
declare i16 @sparrow__http__requests__worker_s3755308694(ptr nonnull readonly dereferenceable(1651))
declare i64 @sparrow__http__requests__now_s2724145426(ptr nonnull readonly dereferenceable(1651))
declare i128 @sparrow__http__requests__connection_s3804695972(ptr nonnull readonly dereferenceable(1651))
declare ptr @sparrow__http__requests__trace_s2548968521(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__client_address_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__set_context_s2828936454(ptr nonnull dereferenceable(1651), ptr nonnull readonly dereferenceable(159))
declare void @sparrow__http__requests__load_s3113256782(ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__http__requests__load_head_s3113256782(ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__http__requests__set_client_address_s4140445691(ptr nonnull dereferenceable(1651), {ptr, ptr})
declare void @sparrow__http__requests__set_streamed_s3796603901(ptr nonnull dereferenceable(1651))
declare void @sparrow__http__requests__add_parameter_s3052421905(ptr nonnull dereferenceable(1651), {ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare i32 @sparrow__http__requests__path_first_s4013837098(ptr nonnull readonly dereferenceable(1651))
declare i8 @sparrow__http__requests__is_empty_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__free_s3796603901(ptr nonnull dereferenceable(1651))
declare void @sparrow__http__responses__set_header_s3016099915(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__set_content_type_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr nonnull readonly dereferenceable(51), {ptr, ptr})
declare void @sparrow__http__responses__remove_header_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})
declare void @sparrow__http__responses__set_cookie_s2218535062(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr}, i32, {ptr, ptr}, i8, i8, i8)
declare void @sparrow__http__responses__send_s3223637838(ptr nonnull dereferenceable(51), i16, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__begin_content_s3038229358(ptr nonnull dereferenceable(51), i16, {ptr, ptr})
declare void @sparrow__http__responses__begin_stream_s2174453284(ptr nonnull dereferenceable(51), {ptr, ptr}, i16)
declare void @sparrow__http__responses__send_bytes_s2501522866(ptr nonnull dereferenceable(51), i16, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__fail_s3285478788(ptr nonnull dereferenceable(51), i16)
declare void @sparrow__http__responses__redirect_s2174453284(ptr nonnull dereferenceable(51), {ptr, ptr}, i16)
declare void @sparrow__http__responses__clear_s4078500789(ptr nonnull dereferenceable(51))
declare void @sparrow__http__responses__free_s4078500789(ptr nonnull dereferenceable(51))
declare void @sparrow__http__responses__write_head_s4104401671(ptr nonnull readonly dereferenceable(51), ptr nonnull dereferenceable(21), i64, i8)
@sparrow__metrics__no_labels = external global {ptr, ptr}
declare {ptr, ptr} @sparrow__metrics__label_s3370258454({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__metrics___26_s4100564902({ptr, ptr}, {ptr, ptr})
@sparrow__metrics__no_counter = external global ptr
declare i32 @sparrow__metrics__new_counter_s3888113420({ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__metrics__add_s3350884508(ptr nonnull readonly dereferenceable(4), i32)
declare i64 @sparrow__metrics__value_s2204764152(ptr nonnull readonly dereferenceable(4))
@sparrow__metrics__no_gauge = external global ptr
declare i32 @sparrow__metrics__new_gauge_s4070558539({ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__metrics__set_s3663832579(ptr nonnull readonly dereferenceable(4), i64)
declare void @sparrow__metrics__add_s3663832579(ptr nonnull readonly dereferenceable(4), i64)
declare i64 @sparrow__metrics__value_s2719050921(ptr nonnull readonly dereferenceable(4))
@sparrow__metrics__latency_bounds = external global {ptr, ptr}
@sparrow__metrics__no_histogram = external global ptr
declare i64 @sparrow__metrics__new_histogram_s2386800926({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__metrics__observe_s2889034727(ptr nonnull readonly dereferenceable(8), double)
declare void @sparrow__metrics__observe_s3896845488(ptr nonnull readonly dereferenceable(8), i64)
declare i64 @sparrow__metrics__count_s3734066730(ptr nonnull readonly dereferenceable(8))
declare void @sparrow__metrics__write_text_s2642611327(ptr nonnull dereferenceable(21))
@sparrow__metrics__text_media_type = external global {ptr, ptr}
declare {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__image_s3903280918(i64)
declare {ptr, ptr} @sparrow__strings__image_s4000210170(i32)
declare i64 @sparrow__strings__value_s3864825756({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64)
declare {ptr, ptr} @sparrow__strings__from_c_s3378780558(i64, i32)
declare i8 @sparrow__strings__to_lower_s3252237061(i8)
declare i8 @sparrow__strings__to_upper_s3252237061(i8)
declare {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_upper_s2511072277({ptr, ptr})
declare i32 @sparrow__strings__index_s3792999481({ptr, ptr}, {ptr, ptr}, i8)
declare i32 @sparrow__strings__index_s4229855066({ptr, ptr}, {ptr, ptr}, i32, i8)
declare i32 @sparrow__strings__index_s2386504720({ptr, ptr}, i8, i8)
declare i32 @sparrow__strings__count_s3374516824({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr}, i8)
declare {ptr, ptr} @sparrow__strings__head_s2408407475({ptr, ptr}, i32, i8)
declare {ptr, ptr} @sparrow__strings__tail_s2408407475({ptr, ptr}, i32, i8)
declare i32 @sparrow__strings__hash_s2236311633({ptr, ptr})
declare i32 @sparrow__strings__hash_case_insensitive_s2236311633({ptr, ptr})
declare i8 @sparrow__strings__equal_case_insensitive_s3429916118({ptr, ptr}, {ptr, ptr})
@sparrow__strings__null_str_unbound = external global ptr
declare ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr nonnull readonly dereferenceable(24))
declare i32 @sparrow__strings__length_s4131204560(ptr nonnull readonly dereferenceable(24))
declare i8 @sparrow__strings__element_s3832266087(ptr nonnull readonly dereferenceable(24), i32)
declare {ptr, ptr} @sparrow__strings__slice_s2760011317(ptr nonnull readonly dereferenceable(24), i32, i32)
declare i32 @sparrow__strings__index_s3788277989(ptr nonnull readonly dereferenceable(24), {ptr, ptr}, i32)
declare ptr @sparrow__strings___26_s2719742189(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare ptr @sparrow__strings___26_s2497048015(ptr nonnull readonly dereferenceable(24), {ptr, ptr})
declare ptr @sparrow__strings___26_s3641713379({ptr, ptr}, ptr nonnull readonly dereferenceable(24))
declare ptr @sparrow__strings___26_s3229269726(ptr nonnull readonly dereferenceable(24), i8)
declare i8 @sparrow__strings___3d_s2478752434(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare i8 @sparrow__strings___3d_s3858517824(ptr nonnull readonly dereferenceable(24), {ptr, ptr})
declare i8 @sparrow__strings___3c_s2478752434(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare void @sparrow__strings__append_s2452381181(ptr nonnull dereferenceable(24), {ptr, ptr})
declare void @sparrow__strings__append_s3950783022(ptr nonnull dereferenceable(24), i8)
declare void @sparrow__strings__append_s2483277851(ptr nonnull dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare void @sparrow__strings__set_s2452381181(ptr nonnull dereferenceable(24), {ptr, ptr})
declare void @sparrow__strings__replace_element_s3385204551(ptr nonnull dereferenceable(24), i32, i8)
declare void @sparrow__strings__delete_s3761450613(ptr nonnull dereferenceable(24), i32, i32)
declare void @sparrow__strings__insert_s2831483686(ptr nonnull dereferenceable(24), i32, {ptr, ptr})
declare i32 @sparrow__strings__hash_s2897655487(ptr nonnull readonly dereferenceable(24))


; ============================================================
; FUNCTION =
  ; [turboada-runtime-legacy.ada:3868:5]
; ============================================================
define i8 @sparrow__http__limits___3d_s3257194230(ptr nonnull readonly dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1) nounwind uwtable {
entry:
  %t7 = alloca i1  ; record equality
  %left_s12569 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %right_s12570 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:3868:5]
  ; RETURN from =
  store i1 true, ptr %t7
  %t8 = getelementptr i8, ptr %left_s12569, i64 0  ; field
  %t9 = getelementptr i8, ptr %right_s12570, i64 0  ; field
  %t10 = getelementptr i8, ptr %left_s12569, i64 0  ; field
  %t11 = load double, ptr %t10  ; .Tokens
  %t12 = getelementptr i8, ptr %right_s12570, i64 0  ; field
  %t13 = load double, ptr %t12  ; .Tokens
  %t14 = fcmp oeq double %t11, %t13
  %t15 = load i1, ptr %t7
  %t16 = and i1 %t15, %t14
  store i1 %t16, ptr %t7
  %t17 = getelementptr i8, ptr %left_s12569, i64 8  ; field
  %t18 = getelementptr i8, ptr %right_s12570, i64 8  ; field
  %t19 = getelementptr i8, ptr %left_s12569, i64 8  ; field
  %t20 = load i64, ptr %t19  ; .Updated
  %t21 = getelementptr i8, ptr %right_s12570, i64 8  ; field
  %t22 = load i64, ptr %t21  ; .Updated
  %t23 = icmp eq i64 %t20, %t22
  %t24 = load i1, ptr %t7
  %t25 = and i1 %t24, %t23
  store i1 %t25, ptr %t7
  %t26 = load i1, ptr %t7
  %t27 = zext i1 %t26 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t27
}


; ============================================================
; FUNCTION Store
  ; [turboada-runtime-legacy.ada:2623:7]
; ============================================================
define {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__store_s2990097545({ptr, ptr} %p0) inlinehint {
entry:
  %item_s12578 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %item_s12578
  ; [turboada-runtime-legacy.ada:2623:70]
  ; RETURN from Store
  %t5 = load {ptr, ptr}, ptr %item_s12578
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t11 = icmp sgt i32 %a1.first, %a1.last
  br i1 %t11, label %L5, label %L6
L6:
  %t14 = icmp sge i32 %a1.first, 1
  %t15 = icmp sle i32 %a1.first, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L8, label %L7, !prof !1
L7:
  br label %L9
L9:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L8:
  %t20 = icmp sge i32 %a1.last, 1
  %t21 = icmp sle i32 %a1.last, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L11, label %L10, !prof !1
L10:
  br label %L9  ; bound check
L11:
  br label %L5
L5:
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %t30 = add i64 %t28, 8  ; the bounds lead the elements
  %t31 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__keys__element_access, i64 %t30)  ; collection pool
  %t32 = getelementptr i8, ptr %t31, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t32, ptr %a.data, i64 %t28, i1 false)
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %t31, i32 0
  store i32 %a1.first, ptr %a1.first.addr.33
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %t31, i32 1
  store i32 %a1.last, ptr %a1.last.addr.34
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t31, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Copy
  ; [turboada-runtime-legacy.ada:2624:7]
; ============================================================
define {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__copy_s3707480837({ptr, ptr} %p0) inlinehint {
entry:
  %item_s12580 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %item_s12580
  ; [turboada-runtime-legacy.ada:2624:71]
  ; RETURN from Copy
  %t5 = load {ptr, ptr}, ptr %item_s12580
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %t8 = icmp eq ptr %a.data, null
  br i1 %t8, label %L14, label %L15, !prof !0
L14:
  br label %L16
L16:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L15:
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = icmp sgt i32 %a1.first, %a1.last
  br i1 %t15, label %L17, label %L18
L18:
  %t18 = icmp sge i32 %a1.first, 1
  %t19 = icmp sle i32 %a1.first, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L20, label %L19, !prof !1
L19:
  br label %L16  ; bound check
L20:
  %t23 = icmp sge i32 %a1.last, 1
  %t24 = icmp sle i32 %a1.last, 2147483647
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L22, label %L21, !prof !1
L21:
  br label %L16  ; bound check
L22:
  br label %L17
L17:
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %t28 = sub i64 %t27, %t26
  %t29 = add i64 %t28, 1
  %t30 = icmp sgt i64 %t26, %t27
  %t31 = select i1 %t30, i64 0, i64 %t29
  %a.data.32 = extractvalue {ptr, ptr} %t5, 0
  %t33 = add i64 %t31, 8  ; the bounds lead the elements
  %t34 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__keys__element_access, i64 %t33)  ; collection pool
  %t35 = getelementptr i8, ptr %t34, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t35, ptr %a.data.32, i64 %t31, i1 false)
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %t34, i32 0
  store i32 %a1.first, ptr %a1.first.addr.36
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %t34, i32 1
  store i32 %a1.last, ptr %a1.last.addr.37
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t34, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Pointer
  ; [turboada-runtime-legacy.ada:2625:7]
; ============================================================
define {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__pointer_s4134151818(ptr %p0) inlinehint {
entry:
  %item_s12582 = alloca ptr
  store ptr %p0, ptr %item_s12582
  ; [turboada-runtime-legacy.ada:2625:77]
  ; RETURN from Pointer
  %t5 = load ptr, ptr %item_s12582
  %t7 = icmp eq ptr %t5, null
  br i1 %t7, label %L25, label %L26, !prof !0
L25:
  br label %L27
L27:
  %t8 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t8)  ; access check (null dereference)
  unreachable
L26:
  %t6 = load {ptr, ptr}, ptr %t5  ; .ALL dereference
  ret {ptr, ptr} %t6
}


; ============================================================
; FUNCTION Fetch
  ; [turboada-runtime-legacy.ada:2607:7]
; ============================================================
define {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__policy__fetch_s2449464558(ptr %p0) inlinehint {
entry:
  %item_s12594 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L29, label %L28, !prof !1  ; stack extent probe
L28:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L29
L29:
  store ptr %p0, ptr %item_s12594
  ; [turboada-runtime-legacy.ada:2607:83]
  ; RETURN from Fetch
  ; apply Pointer (function)
  %t5 = load ptr, ptr %item_s12594
  %t6 = call {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__pointer_s4134151818(ptr %t5)
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %t9 = icmp eq ptr %a.data, null
  br i1 %t9, label %L30, label %L31, !prof !0
L30:
  br label %L32
L32:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L31:
  %a.data.11 = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = sext i32 %a1.first to i64
  %t18 = sext i32 %a1.last to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %a.block.bytes = add i64 %t23, 8  ; bounds and elements together
  %a.bounds.25 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.26 = getelementptr i8, ptr %a.bounds.25, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.25, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.26, ptr %a.data.11, i64 %t23, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.26, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.25, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; PROCEDURE Free
  ; [turboada-runtime-legacy.ada:4942:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__keys__free_s4119221449(ptr nonnull noalias %p0) {
entry:
  %item_s12599 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:4942:62]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %item_s12599
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t8 = icmp eq ptr %a.data, null
  br i1 %t8, label %L35, label %L36
L36:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t14 = sext i32 %a1.first to i64
  %t15 = sext i32 %a1.last to i64
  %t16 = sub i64 %t15, %t14
  %t17 = add i64 %t16, 1
  %t18 = icmp sgt i64 %t14, %t15
  %t19 = select i1 %t18, i64 0, i64 %t17
  %t20 = icmp slt i64 %t19, 0
  %t21 = select i1 %t20, i64 0, i64 %t19
  %t22 = add i64 %t21, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__limits__bucket_maps__keys__element_access, ptr %a.bounds, i64 %t22)
  br label %L35
L35:
  store {ptr, ptr} zeroinitializer, ptr %item_s12599
  ret void
}


; Package body elaboration
define void @sparrow__http__limits__bucket_maps__keys___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__limits__bucket_maps__keys__free_s4119221449.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__keys.elab  ; Keys body elaborated
  ret void
}


; ============================================================
; FUNCTION Store
  ; [turboada-runtime-legacy.ada:2623:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__elements__store_s4130521261(ptr nonnull readonly dereferenceable(16) %p0) inlinehint {
entry:
  %item_s12605 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:2623:70]
  ; RETURN from Store
  %t6 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__elements__element_access, i64 16)  ; collection pool
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %item_s12605, i64 16, i1 false)
  ret ptr %t6
}


; ============================================================
; FUNCTION Copy
  ; [turboada-runtime-legacy.ada:2624:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__elements__copy_s2471457649(ptr %p0) inlinehint {
entry:
  %item_s12607 = alloca ptr
  store ptr %p0, ptr %item_s12607
  ; [turboada-runtime-legacy.ada:2624:71]
  ; RETURN from Copy
  %t6 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__elements__element_access, i64 16)  ; collection pool
  %t7 = load ptr, ptr %item_s12607
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L43, label %L44, !prof !0
L43:
  br label %L45
L45:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L44:
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %t7, i64 16, i1 false)
  ret ptr %t6
}


; ============================================================
; FUNCTION Pointer
  ; [turboada-runtime-legacy.ada:2625:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__elements__pointer_s2440070568(ptr %p0) inlinehint {
entry:
  %item_s12609 = alloca ptr
  store ptr %p0, ptr %item_s12609
  ; [turboada-runtime-legacy.ada:2625:77]
  ; RETURN from Pointer
  %t5 = load ptr, ptr %item_s12609
  %t7 = icmp eq ptr %t5, null
  br i1 %t7, label %L48, label %L49, !prof !0
L48:
  br label %L50
L50:
  %t8 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t8)  ; access check (null dereference)
  unreachable
L49:
  %t6 = load ptr, ptr %t5  ; .ALL dereference
  ret ptr %t6
}


; ============================================================
; FUNCTION Fetch
  ; [turboada-runtime-legacy.ada:2607:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__elements__policy__fetch_s2856180362(ptr %p0) inlinehint {
entry:
  %item_s12621 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L52, label %L51, !prof !1  ; stack extent probe
L51:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L52
L52:
  store ptr %p0, ptr %item_s12621
  ; [turboada-runtime-legacy.ada:2607:83]
  ; RETURN from Fetch
  ; apply Pointer (function)
  %t5 = load ptr, ptr %item_s12621
  %t6 = call ptr @sparrow__http__limits__bucket_maps__elements__pointer_s2440070568(ptr %t5)
  %t8 = icmp eq ptr %t6, null
  br i1 %t8, label %L53, label %L54, !prof !0
L53:
  br label %L55
L55:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L54:
  %t10 = load i128, ptr %t6, align 1  ; the result travels in registers
  ret i128 %t10
}


; ============================================================
; PROCEDURE Free
  ; [turboada-runtime-legacy.ada:4942:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__elements__free_s3745614618(ptr nonnull noalias dereferenceable(8) %p0) {
entry:
  %item_s12626 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:4942:62]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t6 = load ptr, ptr %item_s12626
  %t7 = icmp eq ptr %t6, null
  br i1 %t7, label %L58, label %L59
L59:
  %t8 = add i64 0, 16  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__limits__bucket_maps__elements__element_access, ptr %t6, i64 %t8)
  br label %L58
L58:
  store ptr null, ptr %item_s12626
  ret void
}


; Package body elaboration
define void @sparrow__http__limits__bucket_maps__elements___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__limits__bucket_maps__elements__free_s3745614618.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__elements.elab  ; Elements body elaborated
  ret void
}

  ; [turboada-runtime-legacy.ada:2997:7]
  ; [turboada-runtime-legacy.ada:2998:7]

; ============================================================
; FUNCTION Is_Empty
  ; [turboada-runtime-legacy.ada:3012:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__is_empty_s2742487744(ptr nonnull readonly dereferenceable(16) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L63, label %L62, !prof !1  ; stack extent probe
L62:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L63
L63:
  %container_s12661 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:3012:81]
  ; RETURN from Is_Empty
  ; apply Length (function)
  %t6 = call i32 @sparrow__http__limits__bucket_maps__core__length_s3375685480(ptr %container_s12661)
  %t7 = add i32 0, 0
  %t8 = icmp eq i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t9
}


; ============================================================
; FUNCTION Copy
  ; [turboada-runtime-legacy.ada:3054:7]
; ============================================================
define i192 @sparrow__http__limits__bucket_maps__core__copy_s3614511375(ptr nonnull readonly dereferenceable(24) %p0) inlinehint {
entry:
  %t5 = alloca [24 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L65, label %L64, !prof !1  ; stack extent probe
L64:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L65
L65:
  %item_s12700 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:3054:61]
  ; RETURN from Copy
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  ; apply Copy (function)
  %t8 = getelementptr i8, ptr %item_s12700, i64 0  ; field
  %t9 = load {ptr, ptr}, ptr %t8  ; .Key
  %t10 = call {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__copy_s3707480837({ptr, ptr} %t9)
  store {ptr, ptr} %t10, ptr %t6
  %t11 = getelementptr i8, ptr %t5, i64 16  ; field
  ; apply Copy (function)
  %t13 = getelementptr i8, ptr %item_s12700, i64 16  ; field
  %t14 = load ptr, ptr %t13  ; .Element
  %t15 = call ptr @sparrow__http__limits__bucket_maps__elements__copy_s2471457649(ptr %t14)
  store ptr %t15, ptr %t11
  %t16 = load i192, ptr %t5, align 1  ; the result travels in registers
  ret i192 %t16
}


; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4913:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__guard__initialize_s3302379233(ptr nonnull noalias dereferenceable(9) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L67, label %L66, !prof !1  ; stack extent probe
L66:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L67
L67:
  %object_s12728 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:4913:65]
  ; IF statement
  ; -- evaluate condition
  %t6 = icmp ne i8 0, 0
  br i1 %t6, label %L69, label %L70  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L69:
  ; [turboada-runtime-legacy.ada:4913:83]
  ; CALL Take
  ; apply Take (procedure)
  %t8 = getelementptr i8, ptr %object_s12728, i64 0  ; field
  %t9 = load ptr, ptr %t8  ; .Lock
  %t11 = getelementptr i8, ptr %object_s12728, i64 8  ; field
  %t12 = load i8, ptr %t11  ; .Mode
  call void @ada__containers__balanced_trees__take_s3467021900(ptr %t9, i8 %t12)
  br label %L68
L70:
  br label %L68
  ; -- END IF
L68:
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4914:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__guard__finalize_s3302379233(ptr nonnull noalias dereferenceable(9) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L72, label %L71, !prof !1  ; stack extent probe
L71:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L72
L72:
  %object_s12729 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:4914:63]
  ; IF statement
  ; -- evaluate condition
  %t6 = icmp ne i8 0, 0
  br i1 %t6, label %L74, label %L75  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L74:
  ; [turboada-runtime-legacy.ada:4914:81]
  ; CALL Drop
  ; apply Drop (procedure)
  %t8 = getelementptr i8, ptr %object_s12729, i64 0  ; field
  %t9 = load ptr, ptr %t8  ; .Lock
  %t11 = getelementptr i8, ptr %object_s12729, i64 8  ; field
  %t12 = load i8, ptr %t11  ; .Mode
  call void @ada__containers__balanced_trees__drop_s3467021900(ptr %t9, i8 %t12)
  br label %L73
L75:
  br label %L73
  ; -- END IF
L73:
  ret void
}


; ============================================================
; FUNCTION Joint
  ; [turboada-runtime-legacy.ada:4915:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__table__guard__joint_s3810552970(ptr nonnull readonly dereferenceable(18) %p0) inlinehint nounwind uwtable {
entry:
  %object_s12731 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:4915:64]
  ; RETURN from Joint
  ; [turboada-runtime-legacy.ada:4915:64]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %object_s12731, i64 8  ; field
  %t7 = load i8, ptr %t6  ; .Mode
  %t9 = icmp eq i8 %t7, 1
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L79, label %L80  ; IF expression condition
L79:
  %t13 = getelementptr i8, ptr %object_s12731, i64 17  ; field
  %t14 = load i8, ptr %t13  ; .Other_Mode
  br label %L81
L81:
  br label %L78
L80:
  %t16 = getelementptr i8, ptr %object_s12731, i64 8  ; field
  %t17 = load i8, ptr %t16  ; .Mode
  br label %L82
L82:
  br label %L78
L78:
  %t18 = phi i8 [ %t14, %L81 ], [ %t17, %L82 ]
  ret i8 %t18
}


; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4916:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__guard__initialize_s4250554248(ptr nonnull noalias dereferenceable(18) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L84, label %L83, !prof !1  ; stack extent probe
L83:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L84
L84:
  %object_s12732 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:4918:11]
  ; IF statement
  ; -- evaluate condition
  %t7 = icmp ne i8 0, 0
  %t8 = xor i1 %t7, 1
  %t6 = zext i1 %t8 to i8
  %t9 = icmp ne i8 %t6, 0
  br i1 %t9, label %L86, label %L87  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L86:
  ; [turboada-runtime-legacy.ada:4918:33]
  ; RETURN from Initialize
  ret void
L87:
  br label %L85
  ; -- END IF
L85:
  ; [turboada-runtime-legacy.ada:4919:11]
  ; IF statement
  ; -- evaluate condition
  %t11 = getelementptr i8, ptr %object_s12732, i64 0  ; field
  %t12 = load ptr, ptr %t11  ; .Lock
  %t14 = getelementptr i8, ptr %object_s12732, i64 9  ; field
  %t15 = load ptr, ptr %t14  ; .Other
  %t16 = icmp eq ptr %t12, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L89, label %L90  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L89:
  ; [turboada-runtime-legacy.ada:4920:13]
  ; CALL Take
  ; apply Take (procedure)
  %t20 = getelementptr i8, ptr %object_s12732, i64 0  ; field
  %t21 = load ptr, ptr %t20  ; .Lock
  ; apply Joint (function)
  %t23 = call i8 @sparrow__http__limits__bucket_maps__core__table__guard__joint_s3810552970(ptr %object_s12732)
  call void @ada__containers__balanced_trees__take_s3467021900(ptr %t21, i8 %t23)
  br label %L88

  ; -- ELSIF #1
  ; [turboada-runtime-legacy.ada:4921:11]
L90:
  %t25 = getelementptr i8, ptr %object_s12732, i64 9  ; field
  %t26 = load ptr, ptr %t25  ; .Other
  %t27 = inttoptr i64 0 to ptr
  %t28 = icmp eq ptr %t26, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br label %Lorelse_check93
Lorelse_check93:
  br i1 %t30, label %Lorelse_done92, label %Lorelse_right91
Lorelse_right91:
  %t32 = getelementptr i8, ptr %object_s12732, i64 0  ; field
  %t33 = load ptr, ptr %t32  ; .Lock
  %t34 = inttoptr i64 0 to ptr
  %t35 = icmp ne ptr %t33, %t34
  %t36 = zext i1 %t35 to i8
  %t37 = icmp ne i8 %t36, 0
  br label %Landthen_check96
Landthen_check96:
  br i1 %t37, label %Landthen_right94, label %Landthen_done95
Landthen_right94:
  %t39 = getelementptr i8, ptr %object_s12732, i64 0  ; field
  %t40 = load ptr, ptr %t39  ; .Lock
  %t41 = icmp eq ptr %t40, null
  br i1 %t41, label %L97, label %L98, !prof !0
L97:
  br label %L99
L99:
  %t42 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t42)  ; access check (null dereference)
  unreachable
L98:
  %t43 = getelementptr i8, ptr %t40, i64 48  ; field
  %t44 = load i32, ptr %t43  ; .Serial
  %t46 = getelementptr i8, ptr %object_s12732, i64 9  ; field
  %t47 = load ptr, ptr %t46  ; .Other
  %t48 = icmp eq ptr %t47, null
  br i1 %t48, label %L100, label %L101, !prof !0
L100:
  br label %L99  ; access check (null dereference)
L101:
  %t49 = getelementptr i8, ptr %t47, i64 48  ; field
  %t50 = load i32, ptr %t49  ; .Serial
  %t51 = icmp slt i32 %t44, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_merge102
Landthen_merge102:
  br label %Landthen_done95
Landthen_done95:
  %t54 = phi i1 [ false, %Landthen_check96 ], [ %t53, %Landthen_merge102 ]
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br label %Lorelse_merge103
Lorelse_merge103:
  br label %Lorelse_done92
Lorelse_done92:
  %t57 = phi i1 [ true, %Lorelse_check93 ], [ %t56, %Lorelse_merge103 ]
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br i1 %t59, label %L104, label %L105  ; ELSIF cond
L104:
  ; [turboada-runtime-legacy.ada:4922:13]
  ; CALL Take
  ; apply Take (procedure)
  %t61 = getelementptr i8, ptr %object_s12732, i64 0  ; field
  %t62 = load ptr, ptr %t61  ; .Lock
  %t64 = getelementptr i8, ptr %object_s12732, i64 8  ; field
  %t65 = load i8, ptr %t64  ; .Mode
  call void @ada__containers__balanced_trees__take_s3467021900(ptr %t62, i8 %t65)
  ; [turboada-runtime-legacy.ada:4923:13]
  ; CALL Take
  ; apply Take (procedure)
  %t67 = getelementptr i8, ptr %object_s12732, i64 9  ; field
  %t68 = load ptr, ptr %t67  ; .Other
  %t70 = getelementptr i8, ptr %object_s12732, i64 17  ; field
  %t71 = load i8, ptr %t70  ; .Other_Mode
  call void @ada__containers__balanced_trees__take_s3467021900(ptr %t68, i8 %t71)
  br label %L88
L105:
  ; -- ELSE branch
  ; [turboada-runtime-legacy.ada:4925:13]
  ; CALL Take
  ; apply Take (procedure)
  %t73 = getelementptr i8, ptr %object_s12732, i64 9  ; field
  %t74 = load ptr, ptr %t73  ; .Other
  %t76 = getelementptr i8, ptr %object_s12732, i64 17  ; field
  %t77 = load i8, ptr %t76  ; .Other_Mode
  call void @ada__containers__balanced_trees__take_s3467021900(ptr %t74, i8 %t77)
  ; [turboada-runtime-legacy.ada:4926:13]
  ; CALL Take
  ; apply Take (procedure)
  %t79 = getelementptr i8, ptr %object_s12732, i64 0  ; field
  %t80 = load ptr, ptr %t79  ; .Lock
  %t82 = getelementptr i8, ptr %object_s12732, i64 8  ; field
  %t83 = load i8, ptr %t82  ; .Mode
  call void @ada__containers__balanced_trees__take_s3467021900(ptr %t80, i8 %t83)
  br label %L88
  ; -- END IF
L88:
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4929:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__guard__finalize_s4250554248(ptr nonnull noalias dereferenceable(18) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L107, label %L106, !prof !1  ; stack extent probe
L106:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L107
L107:
  %object_s12733 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:4931:11]
  ; IF statement
  ; -- evaluate condition
  %t7 = icmp ne i8 0, 0
  %t8 = xor i1 %t7, 1
  %t6 = zext i1 %t8 to i8
  %t9 = icmp ne i8 %t6, 0
  br i1 %t9, label %L109, label %L110  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L109:
  ; [turboada-runtime-legacy.ada:4931:33]
  ; RETURN from Finalize
  ret void
L110:
  br label %L108
  ; -- END IF
L108:
  ; [turboada-runtime-legacy.ada:4932:11]
  ; IF statement
  ; -- evaluate condition
  %t11 = getelementptr i8, ptr %object_s12733, i64 0  ; field
  %t12 = load ptr, ptr %t11  ; .Lock
  %t14 = getelementptr i8, ptr %object_s12733, i64 9  ; field
  %t15 = load ptr, ptr %t14  ; .Other
  %t16 = icmp eq ptr %t12, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L112, label %L113  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L112:
  ; [turboada-runtime-legacy.ada:4933:13]
  ; CALL Drop
  ; apply Drop (procedure)
  %t20 = getelementptr i8, ptr %object_s12733, i64 0  ; field
  %t21 = load ptr, ptr %t20  ; .Lock
  ; apply Joint (function)
  %t23 = call i8 @sparrow__http__limits__bucket_maps__core__table__guard__joint_s3810552970(ptr %object_s12733)
  call void @ada__containers__balanced_trees__drop_s3467021900(ptr %t21, i8 %t23)
  br label %L111
L113:
  ; -- ELSE branch
  ; [turboada-runtime-legacy.ada:4935:13]
  ; CALL Drop
  ; apply Drop (procedure)
  %t25 = getelementptr i8, ptr %object_s12733, i64 9  ; field
  %t26 = load ptr, ptr %t25  ; .Other
  %t28 = getelementptr i8, ptr %object_s12733, i64 17  ; field
  %t29 = load i8, ptr %t28  ; .Other_Mode
  call void @ada__containers__balanced_trees__drop_s3467021900(ptr %t26, i8 %t29)
  ; [turboada-runtime-legacy.ada:4936:13]
  ; CALL Drop
  ; apply Drop (procedure)
  %t31 = getelementptr i8, ptr %object_s12733, i64 0  ; field
  %t32 = load ptr, ptr %t31  ; .Lock
  %t34 = getelementptr i8, ptr %object_s12733, i64 8  ; field
  %t35 = load i8, ptr %t34  ; .Mode
  call void @ada__containers__balanced_trees__drop_s3467021900(ptr %t32, i8 %t35)
  br label %L111
  ; -- END IF
L111:
  ret void
}


; Package body elaboration
define void @sparrow__http__limits__bucket_maps__core__table__guard___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__guard__initialize_s3302379233.elab  ; Initialize body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__guard__finalize_s3302379233.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__guard__initialize_s4250554248.elab  ; Initialize body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__guard__finalize_s4250554248.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__guard.elab  ; Guard body elaborated
  ret void
}


; ============================================================
; FUNCTION New_Data
  ; [turboada-runtime-legacy.ada:2721:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__table__new_data_s3847215387() inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L117, label %L116, !prof !1  ; stack extent probe
L116:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L117
L117:
  ; [turboada-runtime-legacy.ada:2721:50]
  ; RETURN from New_Data
  ; [turboada-runtime-legacy.ada:2721:50]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = icmp ne i8 0, 0
  br i1 %t6, label %L119, label %L120  ; IF expression condition
L119:
  %t8 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__shared_access, i64 36)  ; collection pool
  call void @llvm.memset.p0.i64(ptr %t8, i8 0, i64 36, i1 false)  ; access subcomponents = null
  %t9 = add i32 0, 0
  %t12 = icmp sge i32 %t9, 0
  %t13 = icmp sle i32 %t9, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L122, label %L121, !prof !1
L121:
  br label %L123
L123:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L122:
  %t16 = getelementptr i8, ptr %t8, i64 16  ; Length default
  store i32 %t9, ptr %t16
  ; apply New_Lock (function)
  %t18 = call ptr @ada__containers__balanced_trees__new_lock_s3148830975(i8 0)
  %t19 = getelementptr i8, ptr %t8, i64 28  ; Lock default
  store ptr %t18, ptr %t19
  %t20 = getelementptr i8, ptr %t8, i64 0  ; Buckets
  store {ptr, ptr} zeroinitializer, ptr %t20  ; access default = null
  %t21 = getelementptr i8, ptr %t8, i64 20  ; Counts
  %t22 = add i32 0, 0
  %t25 = icmp sge i32 %t22, 0
  %t26 = icmp sle i32 %t22, 2147483647
  %t27 = and i1 %t25, %t26
  br i1 %t27, label %L125, label %L124, !prof !1
L124:
  br label %L123  ; bound check
L125:
  %t28 = getelementptr i8, ptr %t21, i64 0  ; Busy default
  store i32 %t22, ptr %t28
  %t29 = add i32 0, 0
  %t32 = icmp sge i32 %t29, 0
  %t33 = icmp sle i32 %t29, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L127, label %L126, !prof !1
L126:
  br label %L123  ; bound check
L127:
  %t35 = getelementptr i8, ptr %t21, i64 4  ; Lock default
  store i32 %t29, ptr %t35
  br label %L128
L128:
  br label %L118
L120:
  %t36 = inttoptr i64 0 to ptr
  br label %L129
L129:
  br label %L118
L118:
  %t37 = phi ptr [ %t8, %L128 ], [ %t36, %L129 ]
  ret ptr %t37
}


; ============================================================
; FUNCTION Lock
  ; [turboada-runtime-legacy.ada:2722:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__table__lock_s4167643390(ptr %p0) inlinehint {
entry:
  %data_s12745 = alloca ptr
  store ptr %p0, ptr %data_s12745
  ; [turboada-runtime-legacy.ada:2722:67]
  ; RETURN from Lock
  ; [turboada-runtime-legacy.ada:2722:67]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = icmp ne i8 0, 0
  br label %Landthen_check135
Landthen_check135:
  br i1 %t6, label %Landthen_right133, label %Landthen_done134
Landthen_right133:
  %t7 = load ptr, ptr %data_s12745
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp ne ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_merge136
Landthen_merge136:
  br label %Landthen_done134
Landthen_done134:
  %t12 = phi i1 [ false, %Landthen_check135 ], [ %t11, %Landthen_merge136 ]
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L137, label %L138  ; IF expression condition
L137:
  %t15 = load ptr, ptr %data_s12745
  %t16 = icmp eq ptr %t15, null
  br i1 %t16, label %L139, label %L140, !prof !0
L139:
  br label %L141
L141:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; access check (null dereference)
  unreachable
L140:
  %t18 = getelementptr i8, ptr %t15, i64 28  ; field
  %t19 = load ptr, ptr %t18  ; .Lock
  br label %L142
L142:
  br label %L132
L138:
  %t20 = inttoptr i64 0 to ptr
  br label %L143
L143:
  br label %L132
L132:
  %t21 = phi ptr [ %t19, %L142 ], [ %t20, %L143 ]
  ret ptr %t21
}


; ============================================================
; FUNCTION Slot
  ; [turboada-runtime-legacy.ada:2723:7]
; ============================================================
define i32 @sparrow__http__limits__bucket_maps__core__table__slot_s3264575279(ptr %p0, i32 %p1) inlinehint {
entry:
  %data_s12747 = alloca ptr
  %code_s12748 = alloca i32
  store ptr %p0, ptr %data_s12747
  store i32 %p1, ptr %code_s12748
  ; [turboada-runtime-legacy.ada:2723:88]
  ; RETURN from Slot
  %t5 = load i32, ptr %code_s12748
  ; apply Hash_Type (type conversion)
  %t7 = load ptr, ptr %data_s12747
  %t8 = icmp eq ptr %t7, null
  br i1 %t8, label %L146, label %L147, !prof !0
L146:
  br label %L148
L148:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L147:
  %t10 = getelementptr i8, ptr %t7, i64 0  ; field
  %t11 = load {ptr, ptr}, ptr %t10  ; .Buckets
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %t13 = icmp eq ptr %a.data, null
  br i1 %t13, label %L149, label %L150, !prof !0
L149:
  br label %L148  ; access-to-object attribute prefix is null
L150:
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = zext i32 %a1.first to i64
  %t20 = zext i32 %a1.last to i64
  %t21 = sub i64 %t20, %t19
  %t22 = add i64 %t21, 1
  %t23 = icmp sgt i64 %t19, %t20
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t27 = zext i32 0 to i64
  %t28 = zext i32 4294967295 to i64
  %t29 = icmp uge i64 %t24, %t27
  %t30 = icmp sge i64 %t24, 0
  %t31 = and i1 %t30, %t29
  %t32 = icmp ule i64 %t24, %t28
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L152, label %L151, !prof !1
L151:
  br label %L148  ; bound check
L152:
  %t34 = trunc i64 %t24 to i32
  %t36 = icmp eq i32 %t34, 0
  br i1 %t36, label %L153, label %L154, !prof !0
L153:
  br label %L148  ; division by zero
L154:
  %t35 = urem i32 %t5, %t34
  ret i32 %t35
}


; ============================================================
; FUNCTION Buckets
  ; [turboada-runtime-legacy.ada:2724:7]
; ============================================================
define i32 @sparrow__http__limits__bucket_maps__core__table__buckets_s2322600424(ptr %p0) inlinehint {
entry:
  %data_s12750 = alloca ptr
  store ptr %p0, ptr %data_s12750
  ; [turboada-runtime-legacy.ada:2724:69]
  ; RETURN from Buckets
  ; [turboada-runtime-legacy.ada:2724:69]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load ptr, ptr %data_s12750
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp eq ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br label %Lorelse_check160
Lorelse_check160:
  br i1 %t9, label %Lorelse_done159, label %Lorelse_right158
Lorelse_right158:
  %t10 = load ptr, ptr %data_s12750
  %t11 = icmp eq ptr %t10, null
  br i1 %t11, label %L161, label %L162, !prof !0
L161:
  br label %L163
L163:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; access check (null dereference)
  unreachable
L162:
  %t13 = getelementptr i8, ptr %t10, i64 0  ; field
  %t14 = load {ptr, ptr}, ptr %t13  ; .Buckets
  %t15 = inttoptr i64 0 to ptr
  %t17 = extractvalue {ptr, ptr} %t14, 0
  %t16 = icmp eq ptr %t17, %t15
  %t18 = zext i1 %t16 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Lorelse_merge164
Lorelse_merge164:
  br label %Lorelse_done159
Lorelse_done159:
  %t20 = phi i1 [ true, %Lorelse_check160 ], [ %t19, %Lorelse_merge164 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L165, label %L166  ; IF expression condition
L165:
  %t23 = add i32 0, 0
  br label %L167
L167:
  br label %L157
L166:
  %t25 = load ptr, ptr %data_s12750
  %t26 = icmp eq ptr %t25, null
  br i1 %t26, label %L168, label %L169, !prof !0
L168:
  br label %L163  ; access check (null dereference)
L169:
  %t27 = getelementptr i8, ptr %t25, i64 0  ; field
  %t28 = load {ptr, ptr}, ptr %t27  ; .Buckets
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %t30 = icmp eq ptr %a.data, null
  br i1 %t30, label %L170, label %L171, !prof !0
L170:
  br label %L163  ; access-to-object attribute prefix is null
L171:
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t36 = zext i32 %a1.first to i64
  %t37 = zext i32 %a1.last to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = trunc i64 %t41 to i32
  br label %L172
L172:
  br label %L157
L157:
  %t43 = phi i32 [ %t23, %L167 ], [ %t42, %L172 ]
  ret i32 %t43
}


; ============================================================
; FUNCTION Length
  ; [turboada-runtime-legacy.ada:2725:7]
; ============================================================
define i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %p0) inlinehint {
entry:
  %data_s12752 = alloca ptr
  store ptr %p0, ptr %data_s12752
  ; [turboada-runtime-legacy.ada:2725:68]
  ; RETURN from Length
  ; [turboada-runtime-legacy.ada:2725:68]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load ptr, ptr %data_s12752
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp eq ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L176, label %L177  ; IF expression condition
L176:
  %t10 = add i32 0, 0
  br label %L178
L178:
  br label %L175
L177:
  %t11 = load ptr, ptr %data_s12752
  %t12 = icmp eq ptr %t11, null
  br i1 %t12, label %L179, label %L180, !prof !0
L179:
  br label %L181
L181:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; access check (null dereference)
  unreachable
L180:
  %t14 = getelementptr i8, ptr %t11, i64 16  ; field
  %t15 = load i32, ptr %t14  ; .Length
  br label %L182
L182:
  br label %L175
L175:
  %t16 = phi i32 [ %t10, %L178 ], [ %t15, %L182 ]
  ret i32 %t16
}


; ============================================================
; FUNCTION Counts
  ; [turboada-runtime-legacy.ada:2726:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %p0) inlinehint {
entry:
  %data_s12754 = alloca ptr
  store ptr %p0, ptr %data_s12754
  ; [turboada-runtime-legacy.ada:2726:70]
  ; RETURN from Counts
  ; [turboada-runtime-legacy.ada:2726:70]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load ptr, ptr %data_s12754
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp eq ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L186, label %L187  ; IF expression condition
L186:
  %t10 = inttoptr i64 0 to ptr
  br label %L188
L188:
  br label %L185
L187:
  %t12 = load ptr, ptr %data_s12754
  %t13 = icmp eq ptr %t12, null
  br i1 %t13, label %L189, label %L190, !prof !0
L189:
  br label %L191
L191:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; access check (null dereference)
  unreachable
L190:
  %t15 = getelementptr i8, ptr %t12, i64 20  ; field
  %t11 = getelementptr i8, ptr %t15, i64 0  ; 'Unchecked_Access
  br label %L192
L192:
  br label %L185
L185:
  %t16 = phi ptr [ %t10, %L188 ], [ %t11, %L192 ]
  ret ptr %t16
}


; ============================================================
; FUNCTION First
  ; [turboada-runtime-legacy.ada:5185:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__table__first_s3502384298(ptr %p0, i32 %p1) {
entry:
  %data_s12783 = alloca ptr
  %from_s12784 = alloca i32
  %b_s12785 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L194, label %L193, !prof !1  ; stack extent probe
L193:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L194
L194:
  store ptr %p0, ptr %data_s12783
  store i32 %p1, ptr %from_s12784
  ; [turboada-runtime-legacy.ada:5187:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t5 = load ptr, ptr %data_s12783
  %t6 = call i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t5)
  %t7 = add i32 0, 0
  %t8 = icmp sgt i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L196, label %L197  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L196:
  ; [turboada-runtime-legacy.ada:5188:13]
  ; FOR B IN  ... LOOP
  ; -- storage for loop parameter B
  ; -- compute range bounds
  %t11 = load i32, ptr %from_s12784
  %t13 = load ptr, ptr %data_s12783
  %t14 = icmp eq ptr %t13, null
  br i1 %t14, label %L198, label %L199, !prof !0
L198:
  br label %L200
L200:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; access check (null dereference)
  unreachable
L199:
  %t16 = getelementptr i8, ptr %t13, i64 0  ; field
  %t17 = load {ptr, ptr}, ptr %t16  ; .Buckets
  %a.data = extractvalue {ptr, ptr} %t17, 0
  %t19 = icmp eq ptr %a.data, null
  br i1 %t19, label %L201, label %L202, !prof !0
L201:
  br label %L200  ; access-to-object attribute prefix is null
L202:
  %a.bounds = extractvalue {ptr, ptr} %t17, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %B.range.null = icmp sgt i32 %t11, %a1.last
  br i1 %B.range.null, label %L206, label %L203, !prof !5  ; -> loop.exit / loop.init
L203:
  store i32 %t11, ptr %b_s12785
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L204
L204:
  %t25 = load i32, ptr %b_s12785
  ; [turboada-runtime-legacy.ada:5189:15]
  ; IF statement
  ; -- evaluate condition
  %t26 = load ptr, ptr %data_s12783
  %t27 = icmp eq ptr %t26, null
  br i1 %t27, label %L208, label %L209, !prof !0
L208:
  br label %L200  ; access check (null dereference)
L209:
  %t28 = getelementptr i8, ptr %t26, i64 0  ; field
  %t29 = load {ptr, ptr}, ptr %t28  ; .Buckets
  %a.data.30 = extractvalue {ptr, ptr} %t29, 0
  %a.bounds.31 = extractvalue {ptr, ptr} %t29, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %t36 = icmp eq ptr %a.data.30, null
  br i1 %t36, label %L210, label %L211, !prof !0
L210:
  br label %L200  ; access check (null dereference)
L211:
  %t37 = load i32, ptr %b_s12785
  %a.last = sext i32 %t37 to i64
  %t39 = sext i32 %a1.first to i64
  %t40 = sext i32 %a1.last.35 to i64
  %index.offset = sub i64 %a.last, %t39  ; index - first
  %t42 = sub i64 %t40, %t39
  %t43 = add i64 %t42, 1
  %t44 = icmp slt i64 %t43, 1
  %index.room = select i1 %t44, i64 0, i64 %t43  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L212, label %L213, !prof !0
L212:
  br label %L200  ; index check failed
L213:
  %t47 = sext i32 %t37 to i64
  %t48 = zext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t47, %t48  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr %a.data.30, i64 %elt.offset  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr  ; A (I)
  %t52 = inttoptr i64 0 to ptr
  %t53 = icmp ne ptr %a.elt, %t52
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L214, label %L215  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L214:
  ; [turboada-runtime-legacy.ada:5189:48]
  ; RETURN from First
  %t56 = load ptr, ptr %data_s12783
  %t57 = icmp eq ptr %t56, null
  br i1 %t57, label %L216, label %L217, !prof !0
L216:
  br label %L200  ; access check (null dereference)
L217:
  %t58 = getelementptr i8, ptr %t56, i64 0  ; field
  %t59 = load {ptr, ptr}, ptr %t58  ; .Buckets
  %a.data.60 = extractvalue {ptr, ptr} %t59, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = icmp eq ptr %a.data.60, null
  br i1 %t66, label %L218, label %L219, !prof !0
L218:
  br label %L200  ; access check (null dereference)
L219:
  %t67 = load i32, ptr %b_s12785
  %a.last.68 = sext i32 %t67 to i64
  %t69 = sext i32 %a1.first.63 to i64
  %t70 = sext i32 %a1.last.65 to i64
  %index.offset.71 = sub i64 %a.last.68, %t69  ; index - first
  %t72 = sub i64 %t70, %t69
  %t73 = add i64 %t72, 1
  %t74 = icmp slt i64 %t73, 1
  %index.room.75 = select i1 %t74, i64 0, i64 %t73  ; the elements
  %index.outside.76 = icmp uge i64 %index.offset.71, %index.room.75
  br i1 %index.outside.76, label %L220, label %L221, !prof !0
L220:
  br label %L200  ; index check failed
L221:
  %t77 = sext i32 %t67 to i64
  %t78 = zext i32 %a1.first.63 to i64
  %elt.offset.79 = sub nsw i64 %t77, %t78  ; index - A'FIRST
  %a.elt.addr.80 = getelementptr inbounds ptr, ptr %a.data.60, i64 %elt.offset.79  ; &A (I)
  %a.elt.81 = load ptr, ptr %a.elt.addr.80  ; A (I)
  ret ptr %a.elt.81
L215:
  br label %L207
  ; -- END IF
L207:
  br label %L205
L205:
  %B.at.last = icmp eq i32 %t25, %a1.last
  br i1 %B.at.last, label %L206, label %L222  ; -> loop.exit / loop.inc
L222:
  %t83 = add nuw i32 %t25, 1
  store i32 %t83, ptr %b_s12785
  br label %L204
L206:
  br label %L195
L197:
  br label %L195
  ; -- END IF
L195:
  ; [turboada-runtime-legacy.ada:5192:11]
  ; RETURN from First
  %t84 = inttoptr i64 0 to ptr
  ret ptr %t84
}


; ============================================================
; FUNCTION Next
  ; [turboada-runtime-legacy.ada:5194:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__table__next_s4241558549(ptr %p0, ptr %p1) inlinehint {
entry:
  %data_s12786 = alloca ptr
  %node_s12787 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L224, label %L223, !prof !1  ; stack extent probe
L223:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L224
L224:
  store ptr %p0, ptr %data_s12786
  store ptr %p1, ptr %node_s12787
  ; [turboada-runtime-legacy.ada:5195:10]
  ; RETURN from Next
  ; [turboada-runtime-legacy.ada:5195:10]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t5 = load ptr, ptr %node_s12787
  %t6 = icmp eq ptr %t5, null
  br i1 %t6, label %L226, label %L227, !prof !0
L226:
  br label %L228
L228:
  %t7 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t7)  ; access check (null dereference)
  unreachable
L227:
  %t8 = getelementptr i8, ptr %t5, i64 0  ; field
  %t9 = load ptr, ptr %t8  ; .Next
  %t10 = inttoptr i64 0 to ptr
  %t11 = icmp ne ptr %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L229, label %L230  ; IF expression condition
L229:
  %t14 = load ptr, ptr %node_s12787
  %t15 = icmp eq ptr %t14, null
  br i1 %t15, label %L231, label %L232, !prof !0
L231:
  br label %L228  ; access check (null dereference)
L232:
  %t16 = getelementptr i8, ptr %t14, i64 0  ; field
  %t17 = load ptr, ptr %t16  ; .Next
  br label %L233
L233:
  br label %L225
L230:
  ; -- condition of arm #2
  ; apply Slot (function)
  %t18 = load ptr, ptr %data_s12786
  %t19 = load ptr, ptr %node_s12787
  %t20 = icmp eq ptr %t19, null
  br i1 %t20, label %L234, label %L235, !prof !0
L234:
  br label %L228  ; access check (null dereference)
L235:
  %t21 = getelementptr i8, ptr %t19, i64 8  ; field
  %t22 = load i32, ptr %t21  ; .Hash
  %t23 = call i32 @sparrow__http__limits__bucket_maps__core__table__slot_s3264575279(ptr %t18, i32 %t22)
  %t25 = load ptr, ptr %data_s12786
  %t26 = icmp eq ptr %t25, null
  br i1 %t26, label %L236, label %L237, !prof !0
L236:
  br label %L228  ; access check (null dereference)
L237:
  %t27 = getelementptr i8, ptr %t25, i64 0  ; field
  %t28 = load {ptr, ptr}, ptr %t27  ; .Buckets
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %t30 = icmp eq ptr %a.data, null
  br i1 %t30, label %L238, label %L239, !prof !0
L238:
  br label %L228  ; access-to-object attribute prefix is null
L239:
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t34 = icmp eq i32 %t23, %a1.last
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L240, label %L241  ; IF expression condition
L240:
  %t37 = inttoptr i64 0 to ptr
  br label %L242
L242:
  br label %L225
L241:
  ; apply First (function)
  %t38 = load ptr, ptr %data_s12786
  ; apply Slot (function)
  %t39 = load ptr, ptr %data_s12786
  %t40 = load ptr, ptr %node_s12787
  %t41 = icmp eq ptr %t40, null
  br i1 %t41, label %L243, label %L244, !prof !0
L243:
  br label %L228  ; access check (null dereference)
L244:
  %t42 = getelementptr i8, ptr %t40, i64 8  ; field
  %t43 = load i32, ptr %t42  ; .Hash
  %t44 = call i32 @sparrow__http__limits__bucket_maps__core__table__slot_s3264575279(ptr %t39, i32 %t43)
  %t45 = add i32 0, 1
  %t47 = add i32 %t44, %t45
  %t48 = call ptr @sparrow__http__limits__bucket_maps__core__table__first_s3502384298(ptr %t38, i32 %t47)
  br label %L245
L245:
  br label %L225
L225:
  %t49 = phi ptr [ %t17, %L233 ], [ %t37, %L242 ], [ %t48, %L245 ]
  ret ptr %t49
}


; ============================================================
; PROCEDURE Resize
  ; [turboada-runtime-legacy.ada:5196:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__resize_s2714936982(ptr %p0, i32 %p1) {
entry:
  %data_s12788 = alloca ptr
  %size_s12789 = alloca i32
  %grown_s12790 = alloca {ptr, ptr}
  %node_s12791 = alloca ptr, align 8
  %next_s12792 = alloca ptr, align 8
  %b_s12793 = alloca i32  ; loop parameter
  store ptr %p0, ptr %data_s12788
  store i32 %p1, ptr %size_s12789
  ; [turboada-runtime-legacy.ada:5197:9]
  ; CONST Grown : {ptr, ptr}
  ; apply Hash_Type (type conversion)
  %t6 = load i32, ptr %size_s12789
  %t9 = icmp uge i32 %t6, 0
  %t10 = icmp sge i32 %t6, 0
  %t11 = and i1 %t10, %t9
  %t12 = icmp ule i32 %t6, 4294967295
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L249, label %L248, !prof !1
L248:
  br label %L250
L250:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L249:
  %t15 = add i32 0, 1
  %t17 = sub i32 %t6, %t15
  %t18 = icmp sgt i32 0, %t17
  br i1 %t18, label %L251, label %L252
L252:
  %t21 = icmp uge i32 0, 0
  %t22 = icmp sge i32 0, 0
  %t23 = and i1 %t22, %t21
  %t24 = icmp ule i32 0, 4294967295
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L254, label %L253, !prof !1
L253:
  br label %L250  ; bound check
L254:
  %t28 = icmp uge i32 %t17, 0
  %t29 = icmp sge i32 %t17, 0
  %t30 = and i1 %t29, %t28
  %t31 = icmp ule i32 %t17, 4294967295
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L256, label %L255, !prof !1
L255:
  br label %L250  ; bound check
L256:
  br label %L251
L251:
  %t33 = zext i32 0 to i64
  %t34 = zext i32 %t17 to i64
  %t35 = sub i64 %t34, %t33
  %t36 = add i64 %t35, 1
  %t37 = icmp sgt i64 %t33, %t34
  %t38 = select i1 %t37, i64 0, i64 %t36
  %t39 = mul i64 %t38, 8  ; * element size
  %t40 = add i64 %t39, 8  ; the bounds lead the elements
  %t41 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__bucket_access, i64 %t40)  ; collection pool
  %t42 = getelementptr i8, ptr %t41, i64 8  ; past the bounds
  call void @llvm.memset.p0.i64(ptr %t42, i8 0, i64 %t39, i1 false)  ; array defaults
  %a1.first.addr = getelementptr inbounds i32, ptr %t41, i32 0
  store i32 0, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %t41, i32 1
  store i32 %t17, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t42, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t41, 1
  store {ptr, ptr} %fat, ptr %grown_s12790
  ; [turboada-runtime-legacy.ada:5198:9]
  ; VAR Node : ptr
  store ptr null, ptr %node_s12791  ; default null
  ; [turboada-runtime-legacy.ada:5199:9]
  ; VAR Next : ptr
  store ptr null, ptr %next_s12792  ; default null
  ; [turboada-runtime-legacy.ada:5201:11]
  ; IF statement
  ; -- evaluate condition
  %t47 = load ptr, ptr %data_s12788
  %t48 = icmp eq ptr %t47, null
  br i1 %t48, label %L258, label %L259, !prof !0
L258:
  br label %L250  ; access check (null dereference)
L259:
  %t49 = getelementptr i8, ptr %t47, i64 0  ; field
  %t50 = load {ptr, ptr}, ptr %t49  ; .Buckets
  %t51 = inttoptr i64 0 to ptr
  %t53 = extractvalue {ptr, ptr} %t50, 0
  %t52 = icmp ne ptr %t53, %t51
  %t54 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L260, label %L261  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L260:
  ; [turboada-runtime-legacy.ada:5202:13]
  ; FOR B IN  ... LOOP
  ; -- storage for loop parameter B
  ; -- compute range bounds
  %t56 = load ptr, ptr %data_s12788
  %t57 = icmp eq ptr %t56, null
  br i1 %t57, label %L262, label %L263, !prof !0
L262:
  br label %L250  ; access check (null dereference)
L263:
  %t58 = getelementptr i8, ptr %t56, i64 0  ; field
  %t59 = load {ptr, ptr}, ptr %t58  ; .Buckets
  %a.data = extractvalue {ptr, ptr} %t59, 0
  %t61 = icmp eq ptr %a.data, null
  br i1 %t61, label %L264, label %L265, !prof !0
L264:
  br label %L250  ; access-to-object attribute prefix is null
L265:
  %a.bounds = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.65
  ; -- loop.entry: no iteration at all if the range is null
  %B.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %B.range.null, label %L269, label %L266, !prof !5  ; -> loop.exit / loop.init
L266:
  store i32 %a1.first, ptr %b_s12793
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L267
L267:
  %t69 = load i32, ptr %b_s12793
  ; [turboada-runtime-legacy.ada:5203:15]
  ; ASSIGN Node :=
  %t70 = load ptr, ptr %data_s12788
  %t71 = icmp eq ptr %t70, null
  br i1 %t71, label %L270, label %L271, !prof !0
L270:
  br label %L250  ; access check (null dereference)
L271:
  %t72 = getelementptr i8, ptr %t70, i64 0  ; field
  %t73 = load {ptr, ptr}, ptr %t72  ; .Buckets
  %a.data.74 = extractvalue {ptr, ptr} %t73, 0
  %a.bounds.75 = extractvalue {ptr, ptr} %t73, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = icmp eq ptr %a.data.74, null
  br i1 %t80, label %L272, label %L273, !prof !0
L272:
  br label %L250  ; access check (null dereference)
L273:
  %t81 = load i32, ptr %b_s12793
  %a.last = sext i32 %t81 to i64
  %t83 = sext i32 %a1.first.77 to i64
  %t84 = sext i32 %a1.last.79 to i64
  %index.offset = sub i64 %a.last, %t83  ; index - first
  %t86 = sub i64 %t84, %t83
  %t87 = add i64 %t86, 1
  %t88 = icmp slt i64 %t87, 1
  %index.room = select i1 %t88, i64 0, i64 %t87  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L274, label %L275, !prof !0
L274:
  br label %L250  ; index check failed
L275:
  %t91 = sext i32 %t81 to i64
  %t92 = zext i32 %a1.first.77 to i64
  %elt.offset = sub nsw i64 %t91, %t92  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr %a.data.74, i64 %elt.offset  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr  ; A (I)
  store ptr %a.elt, ptr %node_s12791  ; assignment
  ; [turboada-runtime-legacy.ada:5204:15]
  ; LOOP (anonymous)
  %iteration.mark.97 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L276
  ; -- loop header (L276)
L276:
  ; -- WHILE condition
  %t98 = load ptr, ptr %node_s12791
  %t99 = inttoptr i64 0 to ptr
  %t100 = icmp ne ptr %t98, %t99
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br i1 %t102, label %L277, label %L278  ; WHILE cond -> body/exit
  ; -- loop body (L277)
L277:
  ; [turboada-runtime-legacy.ada:5205:17]
  ; ASSIGN Next :=
  %t103 = load ptr, ptr %node_s12791
  %t104 = icmp eq ptr %t103, null
  br i1 %t104, label %L279, label %L280, !prof !0
L279:
  br label %L250  ; access check (null dereference)
L280:
  %t105 = getelementptr i8, ptr %t103, i64 0  ; field
  %t106 = load ptr, ptr %t105  ; .Next
  store ptr %t106, ptr %next_s12792  ; assignment
  ; [turboada-runtime-legacy.ada:5206:17]
  ; ASSIGN .Next :=
  %t108 = load ptr, ptr %node_s12791
  %t109 = icmp eq ptr %t108, null
  br i1 %t109, label %L281, label %L282, !prof !0
L281:
  br label %L250  ; access check (null dereference)
L282:
  %t110 = getelementptr i8, ptr %t108, i64 0  ; field
  ; apply Grown (symbol)
  %t111 = load {ptr, ptr}, ptr %grown_s12790
  %a.data.112 = extractvalue {ptr, ptr} %t111, 0
  %a.bounds.113 = extractvalue {ptr, ptr} %t111, 1
  %a1.first.addr.114 = getelementptr inbounds i32, ptr %a.bounds.113, i32 0
  %a1.first.115 = load i32, ptr %a1.first.addr.114
  %a1.last.addr.116 = getelementptr inbounds i32, ptr %a.bounds.113, i32 1
  %a1.last.117 = load i32, ptr %a1.last.addr.116
  %t118 = icmp eq ptr %a.data.112, null
  br i1 %t118, label %L283, label %L284, !prof !0
L283:
  br label %L250  ; access check (null dereference)
L284:
  %t119 = load ptr, ptr %node_s12791
  %t120 = icmp eq ptr %t119, null
  br i1 %t120, label %L285, label %L286, !prof !0
L285:
  br label %L250  ; access check (null dereference)
L286:
  %t121 = getelementptr i8, ptr %t119, i64 8  ; field
  %t122 = load i32, ptr %t121  ; .Hash
  ; apply Hash_Type (type conversion)
  %t123 = load i32, ptr %size_s12789
  %t126 = icmp uge i32 %t123, 0
  %t127 = icmp sge i32 %t123, 0
  %t128 = and i1 %t127, %t126
  %t129 = icmp ule i32 %t123, 4294967295
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L288, label %L287, !prof !1
L287:
  br label %L250  ; bound check
L288:
  %t132 = icmp eq i32 %t123, 0
  br i1 %t132, label %L289, label %L290, !prof !0
L289:
  br label %L250  ; division by zero
L290:
  %t131 = urem i32 %t122, %t123
  %a.last.133 = sext i32 %t131 to i64
  %t134 = sext i32 %a1.first.115 to i64
  %t135 = sext i32 %a1.last.117 to i64
  %index.offset.136 = sub i64 %a.last.133, %t134  ; index - first
  %t137 = sub i64 %t135, %t134
  %t138 = add i64 %t137, 1
  %t139 = icmp slt i64 %t138, 1
  %index.room.140 = select i1 %t139, i64 0, i64 %t138  ; the elements
  %index.outside.141 = icmp uge i64 %index.offset.136, %index.room.140
  br i1 %index.outside.141, label %L291, label %L292, !prof !0
L291:
  br label %L250  ; index check failed
L292:
  %t142 = sext i32 %t131 to i64
  %t143 = zext i32 %a1.first.115 to i64
  %elt.offset.144 = sub nsw i64 %t142, %t143  ; index - A'FIRST
  %a.elt.addr.145 = getelementptr inbounds ptr, ptr %a.data.112, i64 %elt.offset.144  ; &A (I)
  %a.elt.146 = load ptr, ptr %a.elt.addr.145  ; A (I)
  store ptr %a.elt.146, ptr %t110  ; assignment
  ; [turboada-runtime-legacy.ada:5207:17]
  ; ASSIGN indexed/slice :=
  %t147 = load {ptr, ptr}, ptr %grown_s12790
  %a.data.148 = extractvalue {ptr, ptr} %t147, 0
  %a.bounds.149 = extractvalue {ptr, ptr} %t147, 1
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.149, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.149, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %t154 = icmp eq ptr %a.data.148, null
  br i1 %t154, label %L293, label %L294, !prof !0
L293:
  br label %L250  ; access check (null dereference)
L294:
  %t155 = load ptr, ptr %node_s12791
  %t156 = icmp eq ptr %t155, null
  br i1 %t156, label %L295, label %L296, !prof !0
L295:
  br label %L250  ; access check (null dereference)
L296:
  %t157 = getelementptr i8, ptr %t155, i64 8  ; field
  %t158 = load i32, ptr %t157  ; .Hash
  ; apply Hash_Type (type conversion)
  %t159 = load i32, ptr %size_s12789
  %t162 = icmp uge i32 %t159, 0
  %t163 = icmp sge i32 %t159, 0
  %t164 = and i1 %t163, %t162
  %t165 = icmp ule i32 %t159, 4294967295
  %t166 = and i1 %t164, %t165
  br i1 %t166, label %L298, label %L297, !prof !1
L297:
  br label %L250  ; bound check
L298:
  %t168 = icmp eq i32 %t159, 0
  br i1 %t168, label %L299, label %L300, !prof !0
L299:
  br label %L250  ; division by zero
L300:
  %t167 = urem i32 %t158, %t159
  %a.last.169 = sext i32 %t167 to i64
  %t170 = sext i32 %a1.first.151 to i64
  %t171 = sext i32 %a1.last.153 to i64
  %index.offset.172 = sub i64 %a.last.169, %t170  ; index - first
  %t173 = sub i64 %t171, %t170
  %t174 = add i64 %t173, 1
  %t175 = icmp slt i64 %t174, 1
  %index.room.176 = select i1 %t175, i64 0, i64 %t174  ; the elements
  %index.outside.177 = icmp uge i64 %index.offset.172, %index.room.176
  br i1 %index.outside.177, label %L301, label %L302, !prof !0
L301:
  br label %L250  ; index check failed
L302:
  %t178 = sext i32 %t167 to i64
  %t179 = zext i32 %a1.first.151 to i64
  %elt.offset.180 = sub nsw i64 %t178, %t179  ; index - A'FIRST
  %a.elt.addr.181 = getelementptr inbounds ptr, ptr %a.data.148, i64 %elt.offset.180  ; &A (I)
  %t182 = load ptr, ptr %node_s12791
  store ptr %t182, ptr %a.elt.addr.181  ; assignment
  ; [turboada-runtime-legacy.ada:5208:17]
  ; ASSIGN Node :=
  %t183 = load ptr, ptr %next_s12792
  store ptr %t183, ptr %node_s12791  ; assignment
  ; -- back to loop header
  br label %L276
  ; -- END LOOP (L278)
L278:
  br label %L268
L268:
  %B.at.last = icmp eq i32 %t69, %a1.last
  br i1 %B.at.last, label %L269, label %L303  ; -> loop.exit / loop.inc
L303:
  %t186 = add nuw i32 %t69, 1
  store i32 %t186, ptr %b_s12793
  br label %L267
L269:
  ; [turboada-runtime-legacy.ada:5211:13]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  %t187 = load ptr, ptr %data_s12788
  %t188 = icmp eq ptr %t187, null
  br i1 %t188, label %L304, label %L305, !prof !0
L304:
  br label %L250  ; access check (null dereference)
L305:
  %t189 = getelementptr i8, ptr %t187, i64 0  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.190 = load {ptr, ptr}, ptr %t189
  %a.data.191 = extractvalue {ptr, ptr} %fat.190, 0
  %t192 = icmp eq ptr %a.data.191, null
  br i1 %t192, label %L306, label %L307
L307:
  %a.bounds.193 = extractvalue {ptr, ptr} %fat.190, 1
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds.193, i32 0
  %a1.first.195 = load i32, ptr %a1.first.addr.194
  %a1.last.addr.196 = getelementptr inbounds i32, ptr %a.bounds.193, i32 1
  %a1.last.197 = load i32, ptr %a1.last.addr.196
  %t198 = zext i32 %a1.first.195 to i64
  %t199 = zext i32 %a1.last.197 to i64
  %t200 = sub i64 %t199, %t198
  %t201 = add i64 %t200, 1
  %t202 = icmp sgt i64 %t198, %t199
  %t203 = select i1 %t202, i64 0, i64 %t201
  %t204 = icmp slt i64 %t203, 0
  %t205 = select i1 %t204, i64 0, i64 %t203
  %t206 = mul i64 %t205, 8  ; * element size
  %t207 = add i64 %t206, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__bucket_access, ptr %a.bounds.193, i64 %t207)
  br label %L306
L306:
  store {ptr, ptr} zeroinitializer, ptr %t189
  br label %L257
L261:
  br label %L257
  ; -- END IF
L257:
  ; [turboada-runtime-legacy.ada:5213:11]
  ; ASSIGN .Buckets :=
  %t208 = load ptr, ptr %data_s12788
  %t209 = icmp eq ptr %t208, null
  br i1 %t209, label %L308, label %L309, !prof !0
L308:
  br label %L250  ; access check (null dereference)
L309:
  %t210 = getelementptr i8, ptr %t208, i64 0  ; field
  %t211 = load {ptr, ptr}, ptr %grown_s12790
  store {ptr, ptr} %t211, ptr %t210  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Reserve
  ; [turboada-runtime-legacy.ada:5215:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__reserve_s2714936982(ptr nonnull noalias dereferenceable(8) %p0, i32 %p1) {
entry:
  %capacity_s12795 = alloca i32
  %t12 = alloca ptr  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L311, label %L310, !prof !1  ; stack extent probe
L310:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L311
L311:
  %data_s12794 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %capacity_s12795
  ; [turboada-runtime-legacy.ada:5217:11]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %capacity_s12795
  ; apply Buckets (function)
  %t6 = load ptr, ptr %data_s12794
  %t7 = call i32 @sparrow__http__limits__bucket_maps__core__table__buckets_s2322600424(ptr %t6)
  %t8 = icmp sle i32 %t5, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L313, label %L314  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L313:
  ; [turboada-runtime-legacy.ada:5217:46]
  ; RETURN from Reserve
  ret void
L314:
  br label %L312
  ; -- END IF
L312:
  ; [turboada-runtime-legacy.ada:5218:11]
  ; CALL Ready
  ; apply Ready (procedure)
  %t13 = load ptr, ptr %data_s12794
  store ptr %t13, ptr %t12  ; copy-in
  call void @sparrow__http__limits__bucket_maps__core__table__ready_s3025334830(ptr %t12, i8 0)
  %t15 = load ptr, ptr %t12  ; copy-out
  store ptr %t15, ptr %data_s12794  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:5219:11]
  ; CALL Resize
  ; apply Resize (procedure)
  %t16 = load ptr, ptr %data_s12794
  %t17 = load i32, ptr %capacity_s12795
  call void @sparrow__http__limits__bucket_maps__core__table__resize_s2714936982(ptr %t16, i32 %t17)
  ret void
}


; ============================================================
; PROCEDURE Ready
  ; [turboada-runtime-legacy.ada:5221:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__ready_s3025334830(ptr nonnull noalias dereferenceable(8) %p0, i8 %p1) {
entry:
  %full_s12797 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L316, label %L315, !prof !1  ; stack extent probe
L315:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L316
L316:
  %data_s12796 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %full_s12797
  ; [turboada-runtime-legacy.ada:5223:11]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i8, ptr %full_s12797
  %t6 = icmp ne i8 %t5, 0
  br i1 %t6, label %L318, label %L319  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L318:
  ; [turboada-runtime-legacy.ada:5223:24]
  ; RAISE ada__containers__capacity_error
  %t7 = ptrtoint ptr @__exc.ada__containers__capacity_error to i64
  call void @__ada_raise(i64 %t7)  ; raise statement
  unreachable
L319:
  br label %L317
  ; -- END IF
L317:
  ; [turboada-runtime-legacy.ada:5224:11]
  ; CALL Check_Cursors
  ; apply Check_Cursors (procedure)
  ; apply Counts (function)
  %t8 = load ptr, ptr %data_s12796
  %t9 = call ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t8)
  call void @ada__containers__balanced_trees__check_cursors_s4070302389(ptr %t9)
  ; [turboada-runtime-legacy.ada:5225:11]
  ; IF statement
  ; -- evaluate condition
  %t10 = load ptr, ptr %data_s12796
  %t11 = inttoptr i64 0 to ptr
  %t12 = icmp eq ptr %t10, %t11
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L321, label %L322  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L321:
  ; [turboada-runtime-legacy.ada:5225:31]
  ; ASSIGN Data :=
  %t16 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__shared_access, i64 36)  ; collection pool
  call void @llvm.memset.p0.i64(ptr %t16, i8 0, i64 36, i1 false)  ; access subcomponents = null
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L324, label %L323, !prof !1
L323:
  br label %L325
L325:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L324:
  %t24 = getelementptr i8, ptr %t16, i64 16  ; Length default
  store i32 %t17, ptr %t24
  ; apply New_Lock (function)
  %t26 = call ptr @ada__containers__balanced_trees__new_lock_s3148830975(i8 0)
  %t27 = getelementptr i8, ptr %t16, i64 28  ; Lock default
  store ptr %t26, ptr %t27
  %t28 = getelementptr i8, ptr %t16, i64 0  ; Buckets
  store {ptr, ptr} zeroinitializer, ptr %t28  ; access default = null
  %t29 = getelementptr i8, ptr %t16, i64 20  ; Counts
  %t30 = add i32 0, 0
  %t33 = icmp sge i32 %t30, 0
  %t34 = icmp sle i32 %t30, 2147483647
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L327, label %L326, !prof !1
L326:
  br label %L325  ; bound check
L327:
  %t36 = getelementptr i8, ptr %t29, i64 0  ; Busy default
  store i32 %t30, ptr %t36
  %t37 = add i32 0, 0
  %t40 = icmp sge i32 %t37, 0
  %t41 = icmp sle i32 %t37, 2147483647
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L329, label %L328, !prof !1
L328:
  br label %L325  ; bound check
L329:
  %t43 = getelementptr i8, ptr %t29, i64 4  ; Lock default
  store i32 %t37, ptr %t43
  store ptr %t16, ptr %data_s12796  ; assignment
  br label %L320
L322:
  br label %L320
  ; -- END IF
L320:
  ret void
}


; ============================================================
; PROCEDURE Link
  ; [turboada-runtime-legacy.ada:5227:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__link_s3217539546(ptr %p0, ptr %p1) {
entry:
  %data_s12798 = alloca ptr
  %node_s12799 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L331, label %L330, !prof !1  ; stack extent probe
L330:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L331
L331:
  store ptr %p0, ptr %data_s12798
  store ptr %p1, ptr %node_s12799
  ; [turboada-runtime-legacy.ada:5229:11]
  ; IF statement
  ; -- evaluate condition
  %t5 = load ptr, ptr %data_s12798
  %t6 = icmp eq ptr %t5, null
  br i1 %t6, label %L333, label %L334, !prof !0
L333:
  br label %L335
L335:
  %t7 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t7)  ; access check (null dereference)
  unreachable
L334:
  %t8 = getelementptr i8, ptr %t5, i64 0  ; field
  %t9 = load {ptr, ptr}, ptr %t8  ; .Buckets
  %t10 = inttoptr i64 0 to ptr
  %t12 = extractvalue {ptr, ptr} %t9, 0
  %t11 = icmp eq ptr %t12, %t10
  %t13 = zext i1 %t11 to i8
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L336, label %L337  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L336:
  ; [turboada-runtime-legacy.ada:5230:13]
  ; CALL Resize
  ; apply Resize (procedure)
  %t15 = load ptr, ptr %data_s12798
  %t16 = add i32 0, 31
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L339, label %L338, !prof !1
L338:
  br label %L335  ; bound check
L339:
  call void @sparrow__http__limits__bucket_maps__core__table__resize_s2714936982(ptr %t15, i32 %t16)
  br label %L332

  ; -- ELSIF #1
  ; [turboada-runtime-legacy.ada:5231:11]
L337:
  %t22 = load ptr, ptr %data_s12798
  %t23 = icmp eq ptr %t22, null
  br i1 %t23, label %L340, label %L341, !prof !0
L340:
  br label %L335  ; access check (null dereference)
L341:
  %t24 = getelementptr i8, ptr %t22, i64 16  ; field
  %t25 = load i32, ptr %t24  ; .Length
  %t27 = load ptr, ptr %data_s12798
  %t28 = icmp eq ptr %t27, null
  br i1 %t28, label %L342, label %L343, !prof !0
L342:
  br label %L335  ; access check (null dereference)
L343:
  %t29 = getelementptr i8, ptr %t27, i64 0  ; field
  %t30 = load {ptr, ptr}, ptr %t29  ; .Buckets
  %a.data = extractvalue {ptr, ptr} %t30, 0
  %t32 = icmp eq ptr %a.data, null
  br i1 %t32, label %L344, label %L345, !prof !0
L344:
  br label %L335  ; access-to-object attribute prefix is null
L345:
  %a.bounds = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t38 = zext i32 %a1.first to i64
  %t39 = zext i32 %a1.last to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t45 = sext i32 %t25 to i64
  %t44 = icmp sge i64 %t45, %t43
  %t46 = zext i1 %t44 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L346, label %L347  ; ELSIF cond
L346:
  ; [turboada-runtime-legacy.ada:5232:13]
  ; CALL Resize
  ; apply Resize (procedure)
  %t48 = load ptr, ptr %data_s12798
  %t49 = add i32 0, 2
  %t51 = load ptr, ptr %data_s12798
  %t52 = icmp eq ptr %t51, null
  br i1 %t52, label %L348, label %L349, !prof !0
L348:
  br label %L335  ; access check (null dereference)
L349:
  %t53 = getelementptr i8, ptr %t51, i64 0  ; field
  %t54 = load {ptr, ptr}, ptr %t53  ; .Buckets
  %a.data.55 = extractvalue {ptr, ptr} %t54, 0
  %t56 = icmp eq ptr %a.data.55, null
  br i1 %t56, label %L350, label %L351, !prof !0
L350:
  br label %L335  ; access-to-object attribute prefix is null
L351:
  %a.bounds.57 = extractvalue {ptr, ptr} %t54, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  %t62 = zext i32 %a1.first.59 to i64
  %t63 = zext i32 %a1.last.61 to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %t69 = sext i32 %t49 to i64
  %t70 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t69, i64 %t67)
  %t71 = extractvalue {i64, i1} %t70, 0
  %t72 = extractvalue {i64, i1} %t70, 1
  br i1 %t72, label %L352, label %L353, !prof !0
L352:
  br label %L335  ; arithmetic overflow
L353:
  %t73 = add i32 0, 1
  %t75 = sext i32 %t73 to i64
  %t76 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t71, i64 %t75)
  %t77 = extractvalue {i64, i1} %t76, 0
  %t78 = extractvalue {i64, i1} %t76, 1
  br i1 %t78, label %L354, label %L355, !prof !0
L354:
  br label %L335  ; arithmetic overflow
L355:
  %t81 = sext i32 0 to i64
  %t82 = sext i32 2147483647 to i64
  %t83 = icmp sge i64 %t77, %t81
  %t84 = icmp sle i64 %t77, %t82
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L357, label %L356, !prof !1
L356:
  br label %L335  ; bound check
L357:
  %t86 = trunc i64 %t77 to i32
  call void @sparrow__http__limits__bucket_maps__core__table__resize_s2714936982(ptr %t48, i32 %t86)
  br label %L332
L347:
  br label %L332
  ; -- END IF
L332:
  ; [turboada-runtime-legacy.ada:5234:11]
  ; ASSIGN .Next :=
  %t87 = load ptr, ptr %node_s12799
  %t88 = icmp eq ptr %t87, null
  br i1 %t88, label %L358, label %L359, !prof !0
L358:
  br label %L335  ; access check (null dereference)
L359:
  %t89 = getelementptr i8, ptr %t87, i64 0  ; field
  %t90 = load ptr, ptr %data_s12798
  %t91 = icmp eq ptr %t90, null
  br i1 %t91, label %L360, label %L361, !prof !0
L360:
  br label %L335  ; access check (null dereference)
L361:
  %t92 = getelementptr i8, ptr %t90, i64 0  ; field
  %t93 = load {ptr, ptr}, ptr %t92  ; .Buckets
  %a.data.94 = extractvalue {ptr, ptr} %t93, 0
  %a.bounds.95 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = icmp eq ptr %a.data.94, null
  br i1 %t100, label %L362, label %L363, !prof !0
L362:
  br label %L335  ; access check (null dereference)
L363:
  ; apply Slot (function)
  %t101 = load ptr, ptr %data_s12798
  %t102 = load ptr, ptr %node_s12799
  %t103 = icmp eq ptr %t102, null
  br i1 %t103, label %L364, label %L365, !prof !0
L364:
  br label %L335  ; access check (null dereference)
L365:
  %t104 = getelementptr i8, ptr %t102, i64 8  ; field
  %t105 = load i32, ptr %t104  ; .Hash
  %t106 = call i32 @sparrow__http__limits__bucket_maps__core__table__slot_s3264575279(ptr %t101, i32 %t105)
  %a.last = sext i32 %t106 to i64
  %t108 = sext i32 %a1.first.97 to i64
  %t109 = sext i32 %a1.last.99 to i64
  %index.offset = sub i64 %a.last, %t108  ; index - first
  %t111 = sub i64 %t109, %t108
  %t112 = add i64 %t111, 1
  %t113 = icmp slt i64 %t112, 1
  %index.room = select i1 %t113, i64 0, i64 %t112  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L366, label %L367, !prof !0
L366:
  br label %L335  ; index check failed
L367:
  %t116 = sext i32 %t106 to i64
  %t117 = zext i32 %a1.first.97 to i64
  %elt.offset = sub nsw i64 %t116, %t117  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr %a.data.94, i64 %elt.offset  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr  ; A (I)
  store ptr %a.elt, ptr %t89  ; assignment
  ; [turboada-runtime-legacy.ada:5235:11]
  ; ASSIGN indexed/slice :=
  %t121 = load ptr, ptr %data_s12798
  %t122 = icmp eq ptr %t121, null
  br i1 %t122, label %L368, label %L369, !prof !0
L368:
  br label %L335  ; access check (null dereference)
L369:
  %t123 = getelementptr i8, ptr %t121, i64 0  ; field
  %t124 = load {ptr, ptr}, ptr %t123  ; .Buckets
  %a.data.125 = extractvalue {ptr, ptr} %t124, 0
  %a.bounds.126 = extractvalue {ptr, ptr} %t124, 1
  %a1.first.addr.127 = getelementptr inbounds i32, ptr %a.bounds.126, i32 0
  %a1.first.128 = load i32, ptr %a1.first.addr.127
  %a1.last.addr.129 = getelementptr inbounds i32, ptr %a.bounds.126, i32 1
  %a1.last.130 = load i32, ptr %a1.last.addr.129
  %t131 = icmp eq ptr %a.data.125, null
  br i1 %t131, label %L370, label %L371, !prof !0
L370:
  br label %L335  ; access check (null dereference)
L371:
  ; apply Slot (function)
  %t132 = load ptr, ptr %data_s12798
  %t133 = load ptr, ptr %node_s12799
  %t134 = icmp eq ptr %t133, null
  br i1 %t134, label %L372, label %L373, !prof !0
L372:
  br label %L335  ; access check (null dereference)
L373:
  %t135 = getelementptr i8, ptr %t133, i64 8  ; field
  %t136 = load i32, ptr %t135  ; .Hash
  %t137 = call i32 @sparrow__http__limits__bucket_maps__core__table__slot_s3264575279(ptr %t132, i32 %t136)
  %a.last.138 = sext i32 %t137 to i64
  %t139 = sext i32 %a1.first.128 to i64
  %t140 = sext i32 %a1.last.130 to i64
  %index.offset.141 = sub i64 %a.last.138, %t139  ; index - first
  %t142 = sub i64 %t140, %t139
  %t143 = add i64 %t142, 1
  %t144 = icmp slt i64 %t143, 1
  %index.room.145 = select i1 %t144, i64 0, i64 %t143  ; the elements
  %index.outside.146 = icmp uge i64 %index.offset.141, %index.room.145
  br i1 %index.outside.146, label %L374, label %L375, !prof !0
L374:
  br label %L335  ; index check failed
L375:
  %t147 = sext i32 %t137 to i64
  %t148 = zext i32 %a1.first.128 to i64
  %elt.offset.149 = sub nsw i64 %t147, %t148  ; index - A'FIRST
  %a.elt.addr.150 = getelementptr inbounds ptr, ptr %a.data.125, i64 %elt.offset.149  ; &A (I)
  %t151 = load ptr, ptr %node_s12799
  store ptr %t151, ptr %a.elt.addr.150  ; assignment
  ; [turboada-runtime-legacy.ada:5236:11]
  ; ASSIGN .Length :=
  %t152 = load ptr, ptr %data_s12798
  %t153 = icmp eq ptr %t152, null
  br i1 %t153, label %L376, label %L377, !prof !0
L376:
  br label %L335  ; access check (null dereference)
L377:
  %t154 = getelementptr i8, ptr %t152, i64 16  ; field
  %t155 = load ptr, ptr %data_s12798
  %t156 = icmp eq ptr %t155, null
  br i1 %t156, label %L378, label %L379, !prof !0
L378:
  br label %L335  ; access check (null dereference)
L379:
  %t157 = getelementptr i8, ptr %t155, i64 16  ; field
  %t158 = load i32, ptr %t157  ; .Length
  %t159 = add i32 0, 1
  %t161 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t158, i32 %t159)
  %t162 = extractvalue {i32, i1} %t161, 0
  %t163 = extractvalue {i32, i1} %t161, 1
  br i1 %t163, label %L380, label %L381, !prof !0
L380:
  br label %L335  ; arithmetic overflow
L381:
  %t166 = icmp sge i32 %t162, 0
  %t167 = icmp sle i32 %t162, 2147483647
  %t168 = and i1 %t166, %t167
  br i1 %t168, label %L383, label %L382, !prof !1
L382:
  br label %L335  ; bound check
L383:
  store i32 %t162, ptr %t154  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Unlink
  ; [turboada-runtime-legacy.ada:5238:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__unlink_s3217539546(ptr %p0, ptr %p1) {
entry:
  %data_s12800 = alloca ptr
  %node_s12801 = alloca ptr
  %prior_s12802 = alloca ptr, align 8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L385, label %L384, !prof !1  ; stack extent probe
L384:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L385
L385:
  store ptr %p0, ptr %data_s12800
  store ptr %p1, ptr %node_s12801
  ; [turboada-runtime-legacy.ada:5239:9]
  ; VAR Prior : ptr
  %t5 = load ptr, ptr %data_s12800
  %t6 = icmp eq ptr %t5, null
  br i1 %t6, label %L386, label %L387, !prof !0
L386:
  br label %L388
L388:
  %t7 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t7)  ; access check (null dereference)
  unreachable
L387:
  %t8 = getelementptr i8, ptr %t5, i64 0  ; field
  %t9 = load {ptr, ptr}, ptr %t8  ; .Buckets
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = icmp eq ptr %a.data, null
  br i1 %t16, label %L389, label %L390, !prof !0
L389:
  br label %L388  ; access check (null dereference)
L390:
  ; apply Slot (function)
  %t17 = load ptr, ptr %data_s12800
  %t18 = load ptr, ptr %node_s12801
  %t19 = icmp eq ptr %t18, null
  br i1 %t19, label %L391, label %L392, !prof !0
L391:
  br label %L388  ; access check (null dereference)
L392:
  %t20 = getelementptr i8, ptr %t18, i64 8  ; field
  %t21 = load i32, ptr %t20  ; .Hash
  %t22 = call i32 @sparrow__http__limits__bucket_maps__core__table__slot_s3264575279(ptr %t17, i32 %t21)
  %a.last = sext i32 %t22 to i64
  %t24 = sext i32 %a1.first to i64
  %t25 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t24  ; index - first
  %t27 = sub i64 %t25, %t24
  %t28 = add i64 %t27, 1
  %t29 = icmp slt i64 %t28, 1
  %index.room = select i1 %t29, i64 0, i64 %t28  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L393, label %L394, !prof !0
L393:
  br label %L388  ; index check failed
L394:
  %t32 = sext i32 %t22 to i64
  %t33 = zext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t32, %t33  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr  ; A (I)
  store ptr %a.elt, ptr %prior_s12802
  ; [turboada-runtime-legacy.ada:5241:11]
  ; IF statement
  ; -- evaluate condition
  %t37 = load ptr, ptr %prior_s12802
  %t38 = load ptr, ptr %node_s12801
  %t39 = icmp eq ptr %t37, %t38
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br i1 %t41, label %L396, label %L397  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L396:
  ; [turboada-runtime-legacy.ada:5242:13]
  ; ASSIGN indexed/slice :=
  %t42 = load ptr, ptr %data_s12800
  %t43 = icmp eq ptr %t42, null
  br i1 %t43, label %L398, label %L399, !prof !0
L398:
  br label %L388  ; access check (null dereference)
L399:
  %t44 = getelementptr i8, ptr %t42, i64 0  ; field
  %t45 = load {ptr, ptr}, ptr %t44  ; .Buckets
  %a.data.46 = extractvalue {ptr, ptr} %t45, 0
  %a.bounds.47 = extractvalue {ptr, ptr} %t45, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t52 = icmp eq ptr %a.data.46, null
  br i1 %t52, label %L400, label %L401, !prof !0
L400:
  br label %L388  ; access check (null dereference)
L401:
  ; apply Slot (function)
  %t53 = load ptr, ptr %data_s12800
  %t54 = load ptr, ptr %node_s12801
  %t55 = icmp eq ptr %t54, null
  br i1 %t55, label %L402, label %L403, !prof !0
L402:
  br label %L388  ; access check (null dereference)
L403:
  %t56 = getelementptr i8, ptr %t54, i64 8  ; field
  %t57 = load i32, ptr %t56  ; .Hash
  %t58 = call i32 @sparrow__http__limits__bucket_maps__core__table__slot_s3264575279(ptr %t53, i32 %t57)
  %a.last.59 = sext i32 %t58 to i64
  %t60 = sext i32 %a1.first.49 to i64
  %t61 = sext i32 %a1.last.51 to i64
  %index.offset.62 = sub i64 %a.last.59, %t60  ; index - first
  %t63 = sub i64 %t61, %t60
  %t64 = add i64 %t63, 1
  %t65 = icmp slt i64 %t64, 1
  %index.room.66 = select i1 %t65, i64 0, i64 %t64  ; the elements
  %index.outside.67 = icmp uge i64 %index.offset.62, %index.room.66
  br i1 %index.outside.67, label %L404, label %L405, !prof !0
L404:
  br label %L388  ; index check failed
L405:
  %t68 = sext i32 %t58 to i64
  %t69 = zext i32 %a1.first.49 to i64
  %elt.offset.70 = sub nsw i64 %t68, %t69  ; index - A'FIRST
  %a.elt.addr.71 = getelementptr inbounds ptr, ptr %a.data.46, i64 %elt.offset.70  ; &A (I)
  %t72 = load ptr, ptr %node_s12801
  %t73 = icmp eq ptr %t72, null
  br i1 %t73, label %L406, label %L407, !prof !0
L406:
  br label %L388  ; access check (null dereference)
L407:
  %t74 = getelementptr i8, ptr %t72, i64 0  ; field
  %t75 = load ptr, ptr %t74  ; .Next
  store ptr %t75, ptr %a.elt.addr.71  ; assignment
  br label %L395
L397:
  ; -- ELSE branch
  ; [turboada-runtime-legacy.ada:5244:13]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L408
  ; -- loop header (L408)
L408:
  ; -- WHILE condition
  %t77 = load ptr, ptr %prior_s12802
  %t78 = icmp eq ptr %t77, null
  br i1 %t78, label %L411, label %L412, !prof !0
L411:
  br label %L388  ; access check (null dereference)
L412:
  %t79 = getelementptr i8, ptr %t77, i64 0  ; field
  %t80 = load ptr, ptr %t79  ; .Next
  %t81 = load ptr, ptr %node_s12801
  %t82 = icmp ne ptr %t80, %t81
  %t83 = zext i1 %t82 to i8
  %t84 = icmp ne i8 %t83, 0
  br i1 %t84, label %L409, label %L410  ; WHILE cond -> body/exit
  ; -- loop body (L409)
L409:
  ; [turboada-runtime-legacy.ada:5244:43]
  ; ASSIGN Prior :=
  %t85 = load ptr, ptr %prior_s12802
  %t86 = icmp eq ptr %t85, null
  br i1 %t86, label %L413, label %L414, !prof !0
L413:
  br label %L388  ; access check (null dereference)
L414:
  %t87 = getelementptr i8, ptr %t85, i64 0  ; field
  %t88 = load ptr, ptr %t87  ; .Next
  store ptr %t88, ptr %prior_s12802  ; assignment
  ; -- back to loop header
  br label %L408
  ; -- END LOOP (L410)
L410:
  ; [turboada-runtime-legacy.ada:5245:13]
  ; ASSIGN .Next :=
  %t90 = load ptr, ptr %prior_s12802
  %t91 = icmp eq ptr %t90, null
  br i1 %t91, label %L415, label %L416, !prof !0
L415:
  br label %L388  ; access check (null dereference)
L416:
  %t92 = getelementptr i8, ptr %t90, i64 0  ; field
  %t93 = load ptr, ptr %node_s12801
  %t94 = icmp eq ptr %t93, null
  br i1 %t94, label %L417, label %L418, !prof !0
L417:
  br label %L388  ; access check (null dereference)
L418:
  %t95 = getelementptr i8, ptr %t93, i64 0  ; field
  %t96 = load ptr, ptr %t95  ; .Next
  store ptr %t96, ptr %t92  ; assignment
  br label %L395
  ; -- END IF
L395:
  ; [turboada-runtime-legacy.ada:5247:11]
  ; ASSIGN .Next :=
  %t97 = load ptr, ptr %node_s12801
  %t98 = icmp eq ptr %t97, null
  br i1 %t98, label %L419, label %L420, !prof !0
L419:
  br label %L388  ; access check (null dereference)
L420:
  %t99 = getelementptr i8, ptr %t97, i64 0  ; field
  %t100 = inttoptr i64 0 to ptr
  store ptr %t100, ptr %t99  ; assignment
  ; [turboada-runtime-legacy.ada:5248:11]
  ; ASSIGN .Length :=
  %t101 = load ptr, ptr %data_s12800
  %t102 = icmp eq ptr %t101, null
  br i1 %t102, label %L421, label %L422, !prof !0
L421:
  br label %L388  ; access check (null dereference)
L422:
  %t103 = getelementptr i8, ptr %t101, i64 16  ; field
  %t104 = load ptr, ptr %data_s12800
  %t105 = icmp eq ptr %t104, null
  br i1 %t105, label %L423, label %L424, !prof !0
L423:
  br label %L388  ; access check (null dereference)
L424:
  %t106 = getelementptr i8, ptr %t104, i64 16  ; field
  %t107 = load i32, ptr %t106  ; .Length
  %t108 = add i32 0, 1
  %t110 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t107, i32 %t108)
  %t111 = extractvalue {i32, i1} %t110, 0
  %t112 = extractvalue {i32, i1} %t110, 1
  br i1 %t112, label %L425, label %L426, !prof !0
L425:
  br label %L388  ; arithmetic overflow
L426:
  %t115 = icmp sge i32 %t111, 0
  %t116 = icmp sle i32 %t111, 2147483647
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L428, label %L427, !prof !1
L427:
  br label %L388  ; bound check
L428:
  store i32 %t111, ptr %t103  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Remove
  ; [turboada-runtime-legacy.ada:5250:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__remove_s3217539546(ptr %p0, ptr %p1) {
entry:
  %data_s12803 = alloca ptr
  %node_s12804 = alloca ptr
  %gone_s12805 = alloca ptr, align 8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L430, label %L429, !prof !1  ; stack extent probe
L429:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L430
L430:
  store ptr %p0, ptr %data_s12803
  store ptr %p1, ptr %node_s12804
  ; [turboada-runtime-legacy.ada:5251:9]
  ; VAR Gone : ptr
  %t5 = load ptr, ptr %node_s12804
  store ptr %t5, ptr %gone_s12805
  ; [turboada-runtime-legacy.ada:5253:11]
  ; IF statement
  ; -- evaluate condition
  %t6 = load ptr, ptr %node_s12804
  %t7 = inttoptr i64 0 to ptr
  %t8 = icmp eq ptr %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L432, label %L433  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L432:
  ; [turboada-runtime-legacy.ada:5253:31]
  ; RETURN from Remove
  ret void
L433:
  br label %L431
  ; -- END IF
L431:
  ; [turboada-runtime-legacy.ada:5254:11]
  ; CALL Check_Cursors
  ; apply Check_Cursors (procedure)
  ; apply Counts (function)
  %t11 = load ptr, ptr %data_s12803
  %t12 = call ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t11)
  call void @ada__containers__balanced_trees__check_cursors_s4070302389(ptr %t12)
  ; [turboada-runtime-legacy.ada:5255:11]
  ; CALL Unlink
  ; apply Unlink (procedure)
  %t13 = load ptr, ptr %data_s12803
  %t14 = load ptr, ptr %node_s12804
  call void @sparrow__http__limits__bucket_maps__core__table__unlink_s3217539546(ptr %t13, ptr %t14)
  ; [turboada-runtime-legacy.ada:5256:11]
  ; CALL Dispose
  ; apply Dispose (procedure)
  %t15 = load ptr, ptr %gone_s12805
  %t16 = icmp eq ptr %t15, null
  br i1 %t16, label %L434, label %L435, !prof !0
L434:
  br label %L436
L436:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; access check (null dereference)
  unreachable
L435:
  %t18 = getelementptr i8, ptr %t15, i64 12  ; field
  call void @sparrow__http__limits__bucket_maps__core__dispose_s3341962273(ptr %t18)
  ; [turboada-runtime-legacy.ada:5257:11]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t20 = load ptr, ptr %gone_s12805
  %t21 = icmp eq ptr %t20, null
  br i1 %t21, label %L437, label %L438
L438:
  %t22 = add i64 0, 36  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__node_access, ptr %t20, i64 %t22)
  br label %L437
L437:
  store ptr null, ptr %gone_s12805
  ret void
}


; ============================================================
; PROCEDURE Release
  ; [turboada-runtime-legacy.ada:5259:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__release_s3170214075(ptr %p0) {
entry:
  %data_s12807 = alloca ptr
  %node_s12808 = alloca ptr, align 8
  %next_s12809 = alloca ptr, align 8
  %b_s12810 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L440, label %L439, !prof !1  ; stack extent probe
L439:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L440
L440:
  store ptr %p0, ptr %data_s12807
  ; [turboada-runtime-legacy.ada:5260:9]
  ; VAR Node : ptr
  store ptr null, ptr %node_s12808  ; default null
  ; [turboada-runtime-legacy.ada:5261:9]
  ; VAR Next : ptr
  store ptr null, ptr %next_s12809  ; default null
  ; [turboada-runtime-legacy.ada:5263:11]
  ; IF statement
  ; -- evaluate condition
  %t5 = load ptr, ptr %data_s12807
  %t6 = icmp eq ptr %t5, null
  br i1 %t6, label %L442, label %L443, !prof !0
L442:
  br label %L444
L444:
  %t7 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t7)  ; access check (null dereference)
  unreachable
L443:
  %t8 = getelementptr i8, ptr %t5, i64 0  ; field
  %t9 = load {ptr, ptr}, ptr %t8  ; .Buckets
  %t10 = inttoptr i64 0 to ptr
  %t12 = extractvalue {ptr, ptr} %t9, 0
  %t11 = icmp eq ptr %t12, %t10
  %t13 = zext i1 %t11 to i8
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L445, label %L446  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L445:
  ; [turboada-runtime-legacy.ada:5263:39]
  ; RETURN from Release
  ret void
L446:
  br label %L441
  ; -- END IF
L441:
  ; [turboada-runtime-legacy.ada:5264:11]
  ; FOR B IN  ... LOOP
  ; -- storage for loop parameter B
  ; -- compute range bounds
  %t15 = load ptr, ptr %data_s12807
  %t16 = icmp eq ptr %t15, null
  br i1 %t16, label %L447, label %L448, !prof !0
L447:
  br label %L444  ; access check (null dereference)
L448:
  %t17 = getelementptr i8, ptr %t15, i64 0  ; field
  %t18 = load {ptr, ptr}, ptr %t17  ; .Buckets
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %t20 = icmp eq ptr %a.data, null
  br i1 %t20, label %L449, label %L450, !prof !0
L449:
  br label %L444  ; access-to-object attribute prefix is null
L450:
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %B.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %B.range.null, label %L454, label %L451, !prof !5  ; -> loop.exit / loop.init
L451:
  store i32 %a1.first, ptr %b_s12810
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L452
L452:
  %t28 = load i32, ptr %b_s12810
  ; [turboada-runtime-legacy.ada:5265:13]
  ; ASSIGN Node :=
  %t29 = load ptr, ptr %data_s12807
  %t30 = icmp eq ptr %t29, null
  br i1 %t30, label %L455, label %L456, !prof !0
L455:
  br label %L444  ; access check (null dereference)
L456:
  %t31 = getelementptr i8, ptr %t29, i64 0  ; field
  %t32 = load {ptr, ptr}, ptr %t31  ; .Buckets
  %a.data.33 = extractvalue {ptr, ptr} %t32, 0
  %a.bounds.34 = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = icmp eq ptr %a.data.33, null
  br i1 %t39, label %L457, label %L458, !prof !0
L457:
  br label %L444  ; access check (null dereference)
L458:
  %t40 = load i32, ptr %b_s12810
  %a.last = sext i32 %t40 to i64
  %t42 = sext i32 %a1.first.36 to i64
  %t43 = sext i32 %a1.last.38 to i64
  %index.offset = sub i64 %a.last, %t42  ; index - first
  %t45 = sub i64 %t43, %t42
  %t46 = add i64 %t45, 1
  %t47 = icmp slt i64 %t46, 1
  %index.room = select i1 %t47, i64 0, i64 %t46  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L459, label %L460, !prof !0
L459:
  br label %L444  ; index check failed
L460:
  %t50 = sext i32 %t40 to i64
  %t51 = zext i32 %a1.first.36 to i64
  %elt.offset = sub nsw i64 %t50, %t51  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr %a.data.33, i64 %elt.offset  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr  ; A (I)
  store ptr %a.elt, ptr %node_s12808  ; assignment
  ; [turboada-runtime-legacy.ada:5266:13]
  ; LOOP (anonymous)
  %iteration.mark.56 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L461
  ; -- loop header (L461)
L461:
  ; -- WHILE condition
  %t57 = load ptr, ptr %node_s12808
  %t58 = inttoptr i64 0 to ptr
  %t59 = icmp ne ptr %t57, %t58
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L462, label %L463  ; WHILE cond -> body/exit
  ; -- loop body (L462)
L462:
  ; [turboada-runtime-legacy.ada:5267:15]
  ; ASSIGN Next :=
  %t62 = load ptr, ptr %node_s12808
  %t63 = icmp eq ptr %t62, null
  br i1 %t63, label %L464, label %L465, !prof !0
L464:
  br label %L444  ; access check (null dereference)
L465:
  %t64 = getelementptr i8, ptr %t62, i64 0  ; field
  %t65 = load ptr, ptr %t64  ; .Next
  store ptr %t65, ptr %next_s12809  ; assignment
  ; [turboada-runtime-legacy.ada:5268:15]
  ; CALL Dispose
  ; apply Dispose (procedure)
  %t67 = load ptr, ptr %node_s12808
  %t68 = icmp eq ptr %t67, null
  br i1 %t68, label %L466, label %L467, !prof !0
L466:
  br label %L444  ; access check (null dereference)
L467:
  %t69 = getelementptr i8, ptr %t67, i64 12  ; field
  call void @sparrow__http__limits__bucket_maps__core__dispose_s3341962273(ptr %t69)
  ; [turboada-runtime-legacy.ada:5269:15]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t71 = load ptr, ptr %node_s12808
  %t72 = icmp eq ptr %t71, null
  br i1 %t72, label %L468, label %L469
L469:
  %t73 = add i64 0, 36  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__node_access, ptr %t71, i64 %t73)
  br label %L468
L468:
  store ptr null, ptr %node_s12808
  ; [turboada-runtime-legacy.ada:5270:15]
  ; ASSIGN Node :=
  %t74 = load ptr, ptr %next_s12809
  store ptr %t74, ptr %node_s12808  ; assignment
  ; -- back to loop header
  br label %L461
  ; -- END LOOP (L463)
L463:
  ; [turboada-runtime-legacy.ada:5272:13]
  ; ASSIGN indexed/slice :=
  %t76 = load ptr, ptr %data_s12807
  %t77 = icmp eq ptr %t76, null
  br i1 %t77, label %L470, label %L471, !prof !0
L470:
  br label %L444  ; access check (null dereference)
L471:
  %t78 = getelementptr i8, ptr %t76, i64 0  ; field
  %t79 = load {ptr, ptr}, ptr %t78  ; .Buckets
  %a.data.80 = extractvalue {ptr, ptr} %t79, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t86 = icmp eq ptr %a.data.80, null
  br i1 %t86, label %L472, label %L473, !prof !0
L472:
  br label %L444  ; access check (null dereference)
L473:
  %t87 = load i32, ptr %b_s12810
  %a.last.88 = sext i32 %t87 to i64
  %t89 = sext i32 %a1.first.83 to i64
  %t90 = sext i32 %a1.last.85 to i64
  %index.offset.91 = sub i64 %a.last.88, %t89  ; index - first
  %t92 = sub i64 %t90, %t89
  %t93 = add i64 %t92, 1
  %t94 = icmp slt i64 %t93, 1
  %index.room.95 = select i1 %t94, i64 0, i64 %t93  ; the elements
  %index.outside.96 = icmp uge i64 %index.offset.91, %index.room.95
  br i1 %index.outside.96, label %L474, label %L475, !prof !0
L474:
  br label %L444  ; index check failed
L475:
  %t97 = sext i32 %t87 to i64
  %t98 = zext i32 %a1.first.83 to i64
  %elt.offset.99 = sub nsw i64 %t97, %t98  ; index - A'FIRST
  %a.elt.addr.100 = getelementptr inbounds ptr, ptr %a.data.80, i64 %elt.offset.99  ; &A (I)
  %t101 = inttoptr i64 0 to ptr
  store ptr %t101, ptr %a.elt.addr.100  ; assignment
  br label %L453
L453:
  %B.at.last = icmp eq i32 %t28, %a1.last
  br i1 %B.at.last, label %L454, label %L476  ; -> loop.exit / loop.inc
L476:
  %t103 = add nuw i32 %t28, 1
  store i32 %t103, ptr %b_s12810
  br label %L452
L454:
  ; [turboada-runtime-legacy.ada:5274:11]
  ; ASSIGN .Length :=
  %t104 = load ptr, ptr %data_s12807
  %t105 = icmp eq ptr %t104, null
  br i1 %t105, label %L477, label %L478, !prof !0
L477:
  br label %L444  ; access check (null dereference)
L478:
  %t106 = getelementptr i8, ptr %t104, i64 16  ; field
  %t107 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Count_Type
  store i32 %t107, ptr %t106  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Clear
  ; [turboada-runtime-legacy.ada:5276:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__clear_s3170214075(ptr %p0) {
entry:
  %data_s12811 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L480, label %L479, !prof !1  ; stack extent probe
L479:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L480
L480:
  store ptr %p0, ptr %data_s12811
  ; [turboada-runtime-legacy.ada:5278:11]
  ; CALL Check_Cursors
  ; apply Check_Cursors (procedure)
  ; apply Counts (function)
  %t5 = load ptr, ptr %data_s12811
  %t6 = call ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t5)
  call void @ada__containers__balanced_trees__check_cursors_s4070302389(ptr %t6)
  ; [turboada-runtime-legacy.ada:5279:11]
  ; IF statement
  ; -- evaluate condition
  %t7 = load ptr, ptr %data_s12811
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp ne ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L482, label %L483  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L482:
  ; [turboada-runtime-legacy.ada:5279:32]
  ; CALL Release
  ; apply Release (procedure)
  %t12 = load ptr, ptr %data_s12811
  call void @sparrow__http__limits__bucket_maps__core__table__release_s3170214075(ptr %t12)
  br label %L481
L483:
  br label %L481
  ; -- END IF
L481:
  ret void
}


; ============================================================
; PROCEDURE Clone
  ; [turboada-runtime-legacy.ada:5281:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__clone_s2267642585(ptr %p0, ptr %p1) {
entry:
  %source_s12813 = alloca ptr
  %into_s12814 = alloca ptr
  %node_s12815 = alloca ptr, align 8
  %b_s12816 = alloca i32  ; loop parameter
  %t176 = alloca i192, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L485, label %L484, !prof !1  ; stack extent probe
L484:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L485
L485:
  store ptr %p0, ptr %source_s12813
  store ptr %p1, ptr %into_s12814
  ; [turboada-runtime-legacy.ada:5282:9]
  ; VAR Node : ptr
  store ptr null, ptr %node_s12815  ; default null
  ; [turboada-runtime-legacy.ada:5284:11]
  ; ASSIGN .Buckets :=
  %t5 = load ptr, ptr %into_s12814
  %t6 = icmp eq ptr %t5, null
  br i1 %t6, label %L486, label %L487, !prof !0
L486:
  br label %L488
L488:
  %t7 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t7)  ; access check (null dereference)
  unreachable
L487:
  %t8 = getelementptr i8, ptr %t5, i64 0  ; field
  %t10 = load ptr, ptr %source_s12813
  %t11 = icmp eq ptr %t10, null
  br i1 %t11, label %L489, label %L490, !prof !0
L489:
  br label %L488  ; access check (null dereference)
L490:
  %t12 = getelementptr i8, ptr %t10, i64 0  ; field
  %t13 = load {ptr, ptr}, ptr %t12  ; .Buckets
  %a.data = extractvalue {ptr, ptr} %t13, 0
  %t15 = icmp eq ptr %a.data, null
  br i1 %t15, label %L491, label %L492, !prof !0
L491:
  br label %L488  ; access-to-object attribute prefix is null
L492:
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t20 = load ptr, ptr %source_s12813
  %t21 = icmp eq ptr %t20, null
  br i1 %t21, label %L493, label %L494, !prof !0
L493:
  br label %L488  ; access check (null dereference)
L494:
  %t22 = getelementptr i8, ptr %t20, i64 0  ; field
  %t23 = load {ptr, ptr}, ptr %t22  ; .Buckets
  %a.data.24 = extractvalue {ptr, ptr} %t23, 0
  %t25 = icmp eq ptr %a.data.24, null
  br i1 %t25, label %L495, label %L496, !prof !0
L495:
  br label %L488  ; access-to-object attribute prefix is null
L496:
  %a.bounds.26 = extractvalue {ptr, ptr} %t23, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t29 = icmp sgt i32 %a1.first, %a1.last
  br i1 %t29, label %L497, label %L498
L498:
  %t32 = icmp uge i32 %a1.first, 0
  %t33 = icmp sge i32 %a1.first, 0
  %t34 = and i1 %t33, %t32
  %t35 = icmp ule i32 %a1.first, 4294967295
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L500, label %L499, !prof !1
L499:
  br label %L488  ; bound check
L500:
  %t39 = icmp uge i32 %a1.last, 0
  %t40 = icmp sge i32 %a1.last, 0
  %t41 = and i1 %t40, %t39
  %t42 = icmp ule i32 %a1.last, 4294967295
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L502, label %L501, !prof !1
L501:
  br label %L488  ; bound check
L502:
  br label %L497
L497:
  %t44 = zext i32 %a1.first to i64
  %t45 = zext i32 %a1.last to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = mul i64 %t49, 8  ; * element size
  %t51 = add i64 %t50, 8  ; the bounds lead the elements
  %t52 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__bucket_access, i64 %t51)  ; collection pool
  %t53 = getelementptr i8, ptr %t52, i64 8  ; past the bounds
  call void @llvm.memset.p0.i64(ptr %t53, i8 0, i64 %t50, i1 false)  ; array defaults
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %t52, i32 0
  store i32 %a1.first, ptr %a1.first.addr.54
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %t52, i32 1
  store i32 %a1.last, ptr %a1.last.addr.55
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t53, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t52, 1
  store {ptr, ptr} %fat, ptr %t8  ; assignment
  ; [turboada-runtime-legacy.ada:5285:11]
  ; ASSIGN .Length :=
  %t58 = load ptr, ptr %into_s12814
  %t59 = icmp eq ptr %t58, null
  br i1 %t59, label %L503, label %L504, !prof !0
L503:
  br label %L488  ; access check (null dereference)
L504:
  %t60 = getelementptr i8, ptr %t58, i64 16  ; field
  %t61 = load ptr, ptr %source_s12813
  %t62 = icmp eq ptr %t61, null
  br i1 %t62, label %L505, label %L506, !prof !0
L505:
  br label %L488  ; access check (null dereference)
L506:
  %t63 = getelementptr i8, ptr %t61, i64 16  ; field
  %t64 = load i32, ptr %t63  ; .Length
  store i32 %t64, ptr %t60  ; assignment
  ; [turboada-runtime-legacy.ada:5286:11]
  ; FOR B IN  ... LOOP
  ; -- storage for loop parameter B
  ; -- compute range bounds
  %t65 = load ptr, ptr %source_s12813
  %t66 = icmp eq ptr %t65, null
  br i1 %t66, label %L507, label %L508, !prof !0
L507:
  br label %L488  ; access check (null dereference)
L508:
  %t67 = getelementptr i8, ptr %t65, i64 0  ; field
  %t68 = load {ptr, ptr}, ptr %t67  ; .Buckets
  %a.data.69 = extractvalue {ptr, ptr} %t68, 0
  %t70 = icmp eq ptr %a.data.69, null
  br i1 %t70, label %L509, label %L510, !prof !0
L509:
  br label %L488  ; access-to-object attribute prefix is null
L510:
  %a.bounds.71 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  ; -- loop.entry: no iteration at all if the range is null
  %B.range.null = icmp sgt i32 %a1.first.73, %a1.last.75
  br i1 %B.range.null, label %L514, label %L511, !prof !5  ; -> loop.exit / loop.init
L511:
  store i32 %a1.first.73, ptr %b_s12816
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L512
L512:
  %t78 = load i32, ptr %b_s12816
  ; [turboada-runtime-legacy.ada:5287:13]
  ; ASSIGN Node :=
  %t79 = load ptr, ptr %source_s12813
  %t80 = icmp eq ptr %t79, null
  br i1 %t80, label %L515, label %L516, !prof !0
L515:
  br label %L488  ; access check (null dereference)
L516:
  %t81 = getelementptr i8, ptr %t79, i64 0  ; field
  %t82 = load {ptr, ptr}, ptr %t81  ; .Buckets
  %a.data.83 = extractvalue {ptr, ptr} %t82, 0
  %a.bounds.84 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %t89 = icmp eq ptr %a.data.83, null
  br i1 %t89, label %L517, label %L518, !prof !0
L517:
  br label %L488  ; access check (null dereference)
L518:
  %t90 = load i32, ptr %b_s12816
  %a.last = sext i32 %t90 to i64
  %t92 = sext i32 %a1.first.86 to i64
  %t93 = sext i32 %a1.last.88 to i64
  %index.offset = sub i64 %a.last, %t92  ; index - first
  %t95 = sub i64 %t93, %t92
  %t96 = add i64 %t95, 1
  %t97 = icmp slt i64 %t96, 1
  %index.room = select i1 %t97, i64 0, i64 %t96  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L519, label %L520, !prof !0
L519:
  br label %L488  ; index check failed
L520:
  %t100 = sext i32 %t90 to i64
  %t101 = zext i32 %a1.first.86 to i64
  %elt.offset = sub nsw i64 %t100, %t101  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr %a.data.83, i64 %elt.offset  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr  ; A (I)
  store ptr %a.elt, ptr %node_s12815  ; assignment
  ; [turboada-runtime-legacy.ada:5288:13]
  ; LOOP (anonymous)
  %iteration.mark.106 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L521
  ; -- loop header (L521)
L521:
  ; -- WHILE condition
  %t107 = load ptr, ptr %node_s12815
  %t108 = inttoptr i64 0 to ptr
  %t109 = icmp ne ptr %t107, %t108
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L522, label %L523  ; WHILE cond -> body/exit
  ; -- loop body (L522)
L522:
  ; [turboada-runtime-legacy.ada:5289:15]
  ; ASSIGN indexed/slice :=
  %t112 = load ptr, ptr %into_s12814
  %t113 = icmp eq ptr %t112, null
  br i1 %t113, label %L524, label %L525, !prof !0
L524:
  br label %L488  ; access check (null dereference)
L525:
  %t114 = getelementptr i8, ptr %t112, i64 0  ; field
  %t115 = load {ptr, ptr}, ptr %t114  ; .Buckets
  %a.data.116 = extractvalue {ptr, ptr} %t115, 0
  %a.bounds.117 = extractvalue {ptr, ptr} %t115, 1
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.117, i32 0
  %a1.first.119 = load i32, ptr %a1.first.addr.118
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.117, i32 1
  %a1.last.121 = load i32, ptr %a1.last.addr.120
  %t122 = icmp eq ptr %a.data.116, null
  br i1 %t122, label %L526, label %L527, !prof !0
L526:
  br label %L488  ; access check (null dereference)
L527:
  %t123 = load i32, ptr %b_s12816
  %a.last.124 = sext i32 %t123 to i64
  %t125 = sext i32 %a1.first.119 to i64
  %t126 = sext i32 %a1.last.121 to i64
  %index.offset.127 = sub i64 %a.last.124, %t125  ; index - first
  %t128 = sub i64 %t126, %t125
  %t129 = add i64 %t128, 1
  %t130 = icmp slt i64 %t129, 1
  %index.room.131 = select i1 %t130, i64 0, i64 %t129  ; the elements
  %index.outside.132 = icmp uge i64 %index.offset.127, %index.room.131
  br i1 %index.outside.132, label %L528, label %L529, !prof !0
L528:
  br label %L488  ; index check failed
L529:
  %t133 = sext i32 %t123 to i64
  %t134 = zext i32 %a1.first.119 to i64
  %elt.offset.135 = sub nsw i64 %t133, %t134  ; index - A'FIRST
  %a.elt.addr.136 = getelementptr inbounds ptr, ptr %a.data.116, i64 %elt.offset.135  ; &A (I)
  %t138 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__node_access, i64 36)  ; collection pool
  %t139 = getelementptr i8, ptr %t138, i64 0  ; field
  %t140 = load ptr, ptr %into_s12814
  %t141 = icmp eq ptr %t140, null
  br i1 %t141, label %L530, label %L531, !prof !0
L530:
  br label %L488  ; access check (null dereference)
L531:
  %t142 = getelementptr i8, ptr %t140, i64 0  ; field
  %t143 = load {ptr, ptr}, ptr %t142  ; .Buckets
  %a.data.144 = extractvalue {ptr, ptr} %t143, 0
  %a.bounds.145 = extractvalue {ptr, ptr} %t143, 1
  %a1.first.addr.146 = getelementptr inbounds i32, ptr %a.bounds.145, i32 0
  %a1.first.147 = load i32, ptr %a1.first.addr.146
  %a1.last.addr.148 = getelementptr inbounds i32, ptr %a.bounds.145, i32 1
  %a1.last.149 = load i32, ptr %a1.last.addr.148
  %t150 = icmp eq ptr %a.data.144, null
  br i1 %t150, label %L532, label %L533, !prof !0
L532:
  br label %L488  ; access check (null dereference)
L533:
  %t151 = load i32, ptr %b_s12816
  %a.last.152 = sext i32 %t151 to i64
  %t153 = sext i32 %a1.first.147 to i64
  %t154 = sext i32 %a1.last.149 to i64
  %index.offset.155 = sub i64 %a.last.152, %t153  ; index - first
  %t156 = sub i64 %t154, %t153
  %t157 = add i64 %t156, 1
  %t158 = icmp slt i64 %t157, 1
  %index.room.159 = select i1 %t158, i64 0, i64 %t157  ; the elements
  %index.outside.160 = icmp uge i64 %index.offset.155, %index.room.159
  br i1 %index.outside.160, label %L534, label %L535, !prof !0
L534:
  br label %L488  ; index check failed
L535:
  %t161 = sext i32 %t151 to i64
  %t162 = zext i32 %a1.first.147 to i64
  %elt.offset.163 = sub nsw i64 %t161, %t162  ; index - A'FIRST
  %a.elt.addr.164 = getelementptr inbounds ptr, ptr %a.data.144, i64 %elt.offset.163  ; &A (I)
  %a.elt.165 = load ptr, ptr %a.elt.addr.164  ; A (I)
  store ptr %a.elt.165, ptr %t139
  %t166 = getelementptr i8, ptr %t138, i64 8  ; field
  %t167 = load ptr, ptr %node_s12815
  %t168 = icmp eq ptr %t167, null
  br i1 %t168, label %L536, label %L537, !prof !0
L536:
  br label %L488  ; access check (null dereference)
L537:
  %t169 = getelementptr i8, ptr %t167, i64 8  ; field
  %t170 = load i32, ptr %t169  ; .Hash
  store i32 %t170, ptr %t166
  %t171 = getelementptr i8, ptr %t138, i64 12  ; field
  ; apply Copy (function)
  %t172 = load ptr, ptr %node_s12815
  %t173 = icmp eq ptr %t172, null
  br i1 %t173, label %L538, label %L539, !prof !0
L538:
  br label %L488  ; access check (null dereference)
L539:
  %t174 = getelementptr i8, ptr %t172, i64 12  ; field
  %t175 = call i192 @sparrow__http__limits__bucket_maps__core__copy_s3614511375(ptr %t174)
  store i192 %t175, ptr %t176, align 8
  call void @llvm.memcpy.p0.p0.i64(ptr %t171, ptr %t176, i64 24, i1 false)
  %t177 = add i32 0, 0  ; static level
  %t178 = add i32 0, 0  ; static level
  %t179 = icmp sgt i32 %t177, %t178
  br i1 %t179, label %L540, label %L541, !prof !0
L540:
  br label %L542
L542:
  %t180 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t180)  ; accessibility check
  unreachable
L541:
  store ptr %t138, ptr %a.elt.addr.136  ; assignment
  ; [turboada-runtime-legacy.ada:5290:15]
  ; ASSIGN Node :=
  %t181 = load ptr, ptr %node_s12815
  %t182 = icmp eq ptr %t181, null
  br i1 %t182, label %L543, label %L544, !prof !0
L543:
  br label %L488  ; access check (null dereference)
L544:
  %t183 = getelementptr i8, ptr %t181, i64 0  ; field
  %t184 = load ptr, ptr %t183  ; .Next
  store ptr %t184, ptr %node_s12815  ; assignment
  ; -- back to loop header
  br label %L521
  ; -- END LOOP (L523)
L523:
  br label %L513
L513:
  %B.at.last = icmp eq i32 %t78, %a1.last.75
  br i1 %B.at.last, label %L514, label %L545  ; -> loop.exit / loop.inc
L545:
  %t187 = add nuw i32 %t78, 1
  store i32 %t187, ptr %b_s12816
  br label %L512
L514:
  ret void
}


; ============================================================
; PROCEDURE Assign
  ; [turboada-runtime-legacy.ada:5294:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__assign_s2267642585(ptr nonnull noalias dereferenceable(8) %p0, ptr %p1) {
entry:
  %source_s12818 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L547, label %L546, !prof !1  ; stack extent probe
L546:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L547
L547:
  %target_s12817 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store ptr %p1, ptr %source_s12818
  ; [turboada-runtime-legacy.ada:5296:11]
  ; CALL Clear
  ; apply Clear (procedure)
  %t5 = load ptr, ptr %target_s12817
  call void @sparrow__http__limits__bucket_maps__core__table__clear_s3170214075(ptr %t5)
  ; [turboada-runtime-legacy.ada:5297:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t6 = load ptr, ptr %source_s12818
  %t7 = call i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t6)
  %t8 = add i32 0, 0
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L549, label %L550  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L549:
  ; [turboada-runtime-legacy.ada:5297:39]
  ; RETURN from Assign
  ret void
L550:
  br label %L548
  ; -- END IF
L548:
  ; [turboada-runtime-legacy.ada:5298:11]
  ; IF statement
  ; -- evaluate condition
  %t12 = load ptr, ptr %target_s12817
  %t13 = inttoptr i64 0 to ptr
  %t14 = icmp eq ptr %t12, %t13
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br i1 %t16, label %L552, label %L553  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L552:
  ; [turboada-runtime-legacy.ada:5298:33]
  ; ASSIGN Target :=
  %t18 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__shared_access, i64 36)  ; collection pool
  call void @llvm.memset.p0.i64(ptr %t18, i8 0, i64 36, i1 false)  ; access subcomponents = null
  %t19 = add i32 0, 0
  %t22 = icmp sge i32 %t19, 0
  %t23 = icmp sle i32 %t19, 2147483647
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L555, label %L554, !prof !1
L554:
  br label %L556
L556:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; bound check
  unreachable
L555:
  %t26 = getelementptr i8, ptr %t18, i64 16  ; Length default
  store i32 %t19, ptr %t26
  ; apply New_Lock (function)
  %t28 = call ptr @ada__containers__balanced_trees__new_lock_s3148830975(i8 0)
  %t29 = getelementptr i8, ptr %t18, i64 28  ; Lock default
  store ptr %t28, ptr %t29
  %t30 = getelementptr i8, ptr %t18, i64 0  ; Buckets
  store {ptr, ptr} zeroinitializer, ptr %t30  ; access default = null
  %t31 = getelementptr i8, ptr %t18, i64 20  ; Counts
  %t32 = add i32 0, 0
  %t35 = icmp sge i32 %t32, 0
  %t36 = icmp sle i32 %t32, 2147483647
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L558, label %L557, !prof !1
L557:
  br label %L556  ; bound check
L558:
  %t38 = getelementptr i8, ptr %t31, i64 0  ; Busy default
  store i32 %t32, ptr %t38
  %t39 = add i32 0, 0
  %t42 = icmp sge i32 %t39, 0
  %t43 = icmp sle i32 %t39, 2147483647
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L560, label %L559, !prof !1
L559:
  br label %L556  ; bound check
L560:
  %t45 = getelementptr i8, ptr %t31, i64 4  ; Lock default
  store i32 %t39, ptr %t45
  store ptr %t18, ptr %target_s12817  ; assignment
  br label %L551
L553:
  br label %L551
  ; -- END IF
L551:
  ; [turboada-runtime-legacy.ada:5299:11]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  %t47 = load ptr, ptr %target_s12817
  %t48 = icmp eq ptr %t47, null
  br i1 %t48, label %L561, label %L562, !prof !0
L561:
  br label %L556  ; access check (null dereference)
L562:
  %t49 = getelementptr i8, ptr %t47, i64 0  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %t49
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t52 = icmp eq ptr %a.data, null
  br i1 %t52, label %L563, label %L564
L564:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t58 = zext i32 %a1.first to i64
  %t59 = zext i32 %a1.last to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t64 = icmp slt i64 %t63, 0
  %t65 = select i1 %t64, i64 0, i64 %t63
  %t66 = mul i64 %t65, 8  ; * element size
  %t67 = add i64 %t66, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__bucket_access, ptr %a.bounds, i64 %t67)
  br label %L563
L563:
  store {ptr, ptr} zeroinitializer, ptr %t49
  ; [turboada-runtime-legacy.ada:5300:11]
  ; CALL Clone
  ; apply Clone (procedure)
  %t68 = load ptr, ptr %source_s12818
  %t69 = load ptr, ptr %target_s12817
  call void @sparrow__http__limits__bucket_maps__core__table__clone_s2267642585(ptr %t68, ptr %t69)
  ret void
}


; ============================================================
; PROCEDURE Move
  ; [turboada-runtime-legacy.ada:5302:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__move_s2267642585(ptr nonnull noalias dereferenceable(8) %p0, ptr nonnull noalias dereferenceable(8) %p1) {
entry:
  %held_s12821 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L566, label %L565, !prof !1  ; stack extent probe
L565:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L566
L566:
  %target_s12819 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %source_s12820 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5303:9]
  ; VAR Held : {ptr, ptr}
  store {ptr, ptr} zeroinitializer, ptr %held_s12821  ; default null
  ; [turboada-runtime-legacy.ada:5305:11]
  ; CALL Check_Cursors
  ; apply Check_Cursors (procedure)
  ; apply Counts (function)
  %t5 = load ptr, ptr %source_s12820
  %t6 = call ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t5)
  call void @ada__containers__balanced_trees__check_cursors_s4070302389(ptr %t6)
  ; [turboada-runtime-legacy.ada:5306:11]
  ; CALL Clear
  ; apply Clear (procedure)
  %t7 = load ptr, ptr %target_s12819
  call void @sparrow__http__limits__bucket_maps__core__table__clear_s3170214075(ptr %t7)
  ; [turboada-runtime-legacy.ada:5307:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t8 = load ptr, ptr %source_s12820
  %t9 = call i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t8)
  %t10 = add i32 0, 0
  %t11 = icmp eq i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L568, label %L569  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L568:
  ; [turboada-runtime-legacy.ada:5307:39]
  ; RETURN from Move
  ret void
L569:
  br label %L567
  ; -- END IF
L567:
  ; [turboada-runtime-legacy.ada:5308:11]
  ; IF statement
  ; -- evaluate condition
  %t14 = load ptr, ptr %target_s12819
  %t15 = inttoptr i64 0 to ptr
  %t16 = icmp eq ptr %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L571, label %L572  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L571:
  ; [turboada-runtime-legacy.ada:5308:33]
  ; ASSIGN Target :=
  %t20 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__shared_access, i64 36)  ; collection pool
  call void @llvm.memset.p0.i64(ptr %t20, i8 0, i64 36, i1 false)  ; access subcomponents = null
  %t21 = add i32 0, 0
  %t24 = icmp sge i32 %t21, 0
  %t25 = icmp sle i32 %t21, 2147483647
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L574, label %L573, !prof !1
L573:
  br label %L575
L575:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; bound check
  unreachable
L574:
  %t28 = getelementptr i8, ptr %t20, i64 16  ; Length default
  store i32 %t21, ptr %t28
  ; apply New_Lock (function)
  %t30 = call ptr @ada__containers__balanced_trees__new_lock_s3148830975(i8 0)
  %t31 = getelementptr i8, ptr %t20, i64 28  ; Lock default
  store ptr %t30, ptr %t31
  %t32 = getelementptr i8, ptr %t20, i64 0  ; Buckets
  store {ptr, ptr} zeroinitializer, ptr %t32  ; access default = null
  %t33 = getelementptr i8, ptr %t20, i64 20  ; Counts
  %t34 = add i32 0, 0
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L577, label %L576, !prof !1
L576:
  br label %L575  ; bound check
L577:
  %t40 = getelementptr i8, ptr %t33, i64 0  ; Busy default
  store i32 %t34, ptr %t40
  %t41 = add i32 0, 0
  %t44 = icmp sge i32 %t41, 0
  %t45 = icmp sle i32 %t41, 2147483647
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L579, label %L578, !prof !1
L578:
  br label %L575  ; bound check
L579:
  %t47 = getelementptr i8, ptr %t33, i64 4  ; Lock default
  store i32 %t41, ptr %t47
  store ptr %t20, ptr %target_s12819  ; assignment
  br label %L570
L572:
  br label %L570
  ; -- END IF
L570:
  ; [turboada-runtime-legacy.ada:5309:11]
  ; ASSIGN Held :=
  %t49 = load ptr, ptr %target_s12819
  %t50 = icmp eq ptr %t49, null
  br i1 %t50, label %L580, label %L581, !prof !0
L580:
  br label %L575  ; access check (null dereference)
L581:
  %t51 = getelementptr i8, ptr %t49, i64 0  ; field
  %t52 = load {ptr, ptr}, ptr %t51  ; .Buckets
  store {ptr, ptr} %t52, ptr %held_s12821  ; assignment
  ; [turboada-runtime-legacy.ada:5310:11]
  ; ASSIGN .Buckets :=
  %t54 = load ptr, ptr %target_s12819
  %t55 = icmp eq ptr %t54, null
  br i1 %t55, label %L582, label %L583, !prof !0
L582:
  br label %L575  ; access check (null dereference)
L583:
  %t56 = getelementptr i8, ptr %t54, i64 0  ; field
  %t57 = load ptr, ptr %source_s12820
  %t58 = icmp eq ptr %t57, null
  br i1 %t58, label %L584, label %L585, !prof !0
L584:
  br label %L575  ; access check (null dereference)
L585:
  %t59 = getelementptr i8, ptr %t57, i64 0  ; field
  %t60 = load {ptr, ptr}, ptr %t59  ; .Buckets
  store {ptr, ptr} %t60, ptr %t56  ; assignment
  ; [turboada-runtime-legacy.ada:5311:11]
  ; ASSIGN .Length :=
  %t61 = load ptr, ptr %target_s12819
  %t62 = icmp eq ptr %t61, null
  br i1 %t62, label %L586, label %L587, !prof !0
L586:
  br label %L575  ; access check (null dereference)
L587:
  %t63 = getelementptr i8, ptr %t61, i64 16  ; field
  %t64 = load ptr, ptr %source_s12820
  %t65 = icmp eq ptr %t64, null
  br i1 %t65, label %L588, label %L589, !prof !0
L588:
  br label %L575  ; access check (null dereference)
L589:
  %t66 = getelementptr i8, ptr %t64, i64 16  ; field
  %t67 = load i32, ptr %t66  ; .Length
  store i32 %t67, ptr %t63  ; assignment
  ; [turboada-runtime-legacy.ada:5312:11]
  ; ASSIGN .Buckets :=
  %t68 = load ptr, ptr %source_s12820
  %t69 = icmp eq ptr %t68, null
  br i1 %t69, label %L590, label %L591, !prof !0
L590:
  br label %L575  ; access check (null dereference)
L591:
  %t70 = getelementptr i8, ptr %t68, i64 0  ; field
  %t71 = load {ptr, ptr}, ptr %held_s12821
  store {ptr, ptr} %t71, ptr %t70  ; assignment
  ; [turboada-runtime-legacy.ada:5313:11]
  ; ASSIGN .Length :=
  %t72 = load ptr, ptr %source_s12820
  %t73 = icmp eq ptr %t72, null
  br i1 %t73, label %L592, label %L593, !prof !0
L592:
  br label %L575  ; access check (null dereference)
L593:
  %t74 = getelementptr i8, ptr %t72, i64 16  ; field
  %t75 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Count_Type
  store i32 %t75, ptr %t74  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:5315:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__initialize_s3247733943(ptr nonnull noalias dereferenceable(12) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L595, label %L594, !prof !1  ; stack extent probe
L594:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L595
L595:
  %object_s12822 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5315:62]
  ; ASSIGN .Data :=
  %t6 = getelementptr i8, ptr %object_s12822, i64 4  ; field
  %t7 = call ptr @sparrow__http__limits__bucket_maps__core__table__new_data_s3847215387()
  store ptr %t7, ptr %t6  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Adjust
  ; [turboada-runtime-legacy.ada:5316:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__adjust_s3247733943(ptr nonnull noalias dereferenceable(12) %p0) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %source_s12824 = alloca ptr, align 8
  %t15 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_1
  %t16 = load i64, ptr @__rt_cbnd_1
  store i64 %t16, ptr %t15
  %held_s12825 = alloca [9 x i8], align 8  ; record type
  %t35 = alloca ptr
  %t38 = alloca i8
  %t108 = alloca ptr
  %t118 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L597, label %L596, !prof !1  ; stack extent probe
L596:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L597
L597:
  %object_s12823 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L598
L600:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L599
L598:
  ; [turboada-runtime-legacy.ada:5317:9]
  ; CONST Source : ptr
  %t10 = getelementptr i8, ptr %object_s12823, i64 4  ; field
  %t11 = load ptr, ptr %t10  ; .Data
  store ptr %t11, ptr %source_s12824
  ; [turboada-runtime-legacy.ada:5318:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t12 = load ptr, ptr %source_s12824
  %t13 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__lock_s4167643390(ptr %t12)
          to label %L602 unwind label %L601
L602:
  %t14 = ptrtoint ptr %t13 to i64
  store i64 %t14, ptr @__rt_cbnd_1
  store i64 %t14, ptr %t15
  %t17 = getelementptr i8, ptr %held_s12825, i64 0
  call void @llvm.memset.p0.i64(ptr %t17, i8 0, i64 9, i1 false)  ; cleared
  %t18 = getelementptr i8, ptr %held_s12825, i64 0
  %t19 = load i64, ptr %t15
  %t20 = inttoptr i64 %t19 to ptr
  %t21 = getelementptr i8, ptr %t18, i64 0  ; field
  store ptr %t20, ptr %t21  ; .Lock
  %t25 = sext i8 1 to i32
  %t26 = icmp sge i32 %t25, 0
  %t27 = icmp sle i32 %t25, 2
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L604, label %L603, !prof !1
L603:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  %t30 = inttoptr i64 %t29 to ptr
  store ptr %t30, ptr @__current_exception  ; bound check
  %t31 = load ptr, ptr @__pending_detail
  store ptr %t31, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L600
L604:
  %t32 = getelementptr i8, ptr %t18, i64 8  ; field
  store i8 1, ptr %t32  ; .Mode
  %t33 = getelementptr i8, ptr %t18, i64 0  ; field
  %t34 = load ptr, ptr %t33  ; .Lock
  store ptr %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t18, i64 8  ; field
  %t37 = load i8, ptr %t36  ; .Mode
  store i8 %t37, ptr %t38
  %t39 = getelementptr i8, ptr %t18, i64 0  ; Lock disc bind
  %t40 = getelementptr i8, ptr %t18, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12825)
          to label %L605 unwind label %L601
L605:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:5320:11]
  ; ASSIGN .Data :=
  %t43 = getelementptr i8, ptr %object_s12823, i64 4  ; field
  ; [turboada-runtime-legacy.ada:5320:27]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t45 = icmp ne i8 0, 0
  br label %Lorelse_check609
Lorelse_check609:
  br i1 %t45, label %Lorelse_done608, label %Lorelse_right607
Lorelse_right607:
  ; apply Length (function)
  %t46 = load ptr, ptr %source_s12824
  %t47 = invoke i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t46)
          to label %L610 unwind label %L601
L610:
  %t48 = add i32 0, 0
  %t49 = icmp sgt i32 %t47, %t48
  %t50 = zext i1 %t49 to i8
  %t51 = icmp ne i8 %t50, 0
  br label %Lorelse_merge611
Lorelse_merge611:
  br label %Lorelse_done608
Lorelse_done608:
  %t52 = phi i1 [ true, %Lorelse_check609 ], [ %t51, %Lorelse_merge611 ]
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L612, label %L613  ; IF expression condition
L612:
  %t56 = invoke ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__shared_access, i64 36)  ; collection pool
          to label %L614 unwind label %L601
L614:
  call void @llvm.memset.p0.i64(ptr %t56, i8 0, i64 36, i1 false)  ; access subcomponents = null
  %t57 = add i32 0, 0
  %t60 = icmp sge i32 %t57, 0
  %t61 = icmp sle i32 %t57, 2147483647
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L616, label %L615, !prof !1
L615:
  %t63 = ptrtoint ptr @__exc.constraint_error to i64
  %t64 = inttoptr i64 %t63 to ptr
  store ptr %t64, ptr @__current_exception  ; bound check
  %t65 = load ptr, ptr @__pending_detail
  store ptr %t65, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L600
L616:
  %t66 = getelementptr i8, ptr %t56, i64 16  ; Length default
  store i32 %t57, ptr %t66
  ; apply New_Lock (function)
  %t68 = invoke ptr @ada__containers__balanced_trees__new_lock_s3148830975(i8 0)
          to label %L617 unwind label %L601
L617:
  %t69 = getelementptr i8, ptr %t56, i64 28  ; Lock default
  store ptr %t68, ptr %t69
  %t70 = getelementptr i8, ptr %t56, i64 0  ; Buckets
  store {ptr, ptr} zeroinitializer, ptr %t70  ; access default = null
  %t71 = getelementptr i8, ptr %t56, i64 20  ; Counts
  %t72 = add i32 0, 0
  %t75 = icmp sge i32 %t72, 0
  %t76 = icmp sle i32 %t72, 2147483647
  %t77 = and i1 %t75, %t76
  br i1 %t77, label %L619, label %L618, !prof !1
L618:
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  %t79 = inttoptr i64 %t78 to ptr
  store ptr %t79, ptr @__current_exception  ; bound check
  %t80 = load ptr, ptr @__pending_detail
  store ptr %t80, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L600
L619:
  %t81 = getelementptr i8, ptr %t71, i64 0  ; Busy default
  store i32 %t72, ptr %t81
  %t82 = add i32 0, 0
  %t85 = icmp sge i32 %t82, 0
  %t86 = icmp sle i32 %t82, 2147483647
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L621, label %L620, !prof !1
L620:
  %t88 = ptrtoint ptr @__exc.constraint_error to i64
  %t89 = inttoptr i64 %t88 to ptr
  store ptr %t89, ptr @__current_exception  ; bound check
  %t90 = load ptr, ptr @__pending_detail
  store ptr %t90, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L600
L621:
  %t91 = getelementptr i8, ptr %t71, i64 4  ; Lock default
  store i32 %t82, ptr %t91
  br label %L622
L622:
  br label %L606
L613:
  %t92 = inttoptr i64 0 to ptr
  br label %L623
L623:
  br label %L606
L606:
  %t93 = phi ptr [ %t56, %L622 ], [ %t92, %L623 ]
  store ptr %t93, ptr %t43  ; assignment
  ; [turboada-runtime-legacy.ada:5321:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t94 = load ptr, ptr %source_s12824
  %t95 = invoke i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t94)
          to label %L625 unwind label %L601
L625:
  %t96 = add i32 0, 0
  %t97 = icmp sgt i32 %t95, %t96
  %t98 = zext i1 %t97 to i8
  %t99 = icmp ne i8 %t98, 0
  br i1 %t99, label %L626, label %L627  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L626:
  ; [turboada-runtime-legacy.ada:5321:39]
  ; CALL Clone
  ; apply Clone (procedure)
  %t100 = load ptr, ptr %source_s12824
  %t102 = getelementptr i8, ptr %object_s12823, i64 4  ; field
  %t103 = load ptr, ptr %t102  ; .Data
  invoke void @sparrow__http__limits__bucket_maps__core__table__clone_s2267642585(ptr %t100, ptr %t103)
          to label %L628 unwind label %L601
L628:
  br label %L624
L627:
  br label %L624
  ; -- END IF
L624:
  br label %L629
L601:
  %t104 = landingpad { ptr, i32 }
          cleanup
  br label %L600
L599:
  %t105 = call i64 @__ada_current_exception()
  %t106 = load ptr, ptr @__reported_detail
  %t107 = call ptr @__ada_master_current()
  store ptr %t107, ptr %t108
  br label %L630
L632:
  %t109 = load ptr, ptr %t108
  call void @__ada_master_unwind(ptr %t109)
  br label %L631
L630:
  br label %L634
L634:
  %t110 = load i32, ptr %t5
  switch i32 %t110, label %L635 [ i32 1, label %L636 ]
L636:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12825)
          to label %L637 unwind label %L633
L637:
  br label %L634
L633:
  %t113 = landingpad { ptr, i32 }
          cleanup
  br label %L632
L631:
  store i8 1, ptr @__finalize_failed
  br label %L634
L635:
  %t114 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t115 = icmp ne i8 %t114, 0
  br i1 %t115, label %L638, label %L639, !prof !0
L638:
  br label %L640
L640:
  %t116 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t116)  ; a Finalize propagated an exception
  unreachable
L639:
  store ptr %t106, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t105)  ; propagates after finalization
  unreachable
L629:
  %t117 = call ptr @__ada_master_current()
  store ptr %t117, ptr %t118
  br label %L641
L643:
  %t119 = load ptr, ptr %t118
  call void @__ada_master_unwind(ptr %t119)
  br label %L642
L641:
  br label %L645
L645:
  %t120 = load i32, ptr %t5
  switch i32 %t120, label %L646 [ i32 1, label %L647 ]
L647:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12825)
          to label %L648 unwind label %L644
L648:
  br label %L645
L644:
  %t123 = landingpad { ptr, i32 }
          cleanup
  br label %L643
L642:
  store i8 1, ptr @__finalize_failed
  br label %L645
L646:
  %t124 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t125 = icmp ne i8 %t124, 0
  br i1 %t125, label %L649, label %L650, !prof !0
L649:
  br label %L640  ; a Finalize propagated an exception
L650:
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:5323:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__table__finalize_s3247733943(ptr nonnull noalias dereferenceable(12) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L652, label %L651, !prof !1  ; stack extent probe
L651:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L652
L652:
  %object_s12826 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5325:11]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %object_s12826, i64 4  ; field
  %t7 = load ptr, ptr %t6  ; .Data
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp eq ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L654, label %L655  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L654:
  ; [turboada-runtime-legacy.ada:5325:38]
  ; RETURN from Finalize
  ret void
L655:
  br label %L653
  ; -- END IF
L653:
  ; [turboada-runtime-legacy.ada:5326:11]
  ; CALL Release
  ; apply Release (procedure)
  %t13 = getelementptr i8, ptr %object_s12826, i64 4  ; field
  %t14 = load ptr, ptr %t13  ; .Data
  call void @sparrow__http__limits__bucket_maps__core__table__release_s3170214075(ptr %t14)
  ; [turboada-runtime-legacy.ada:5327:11]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  %t16 = getelementptr i8, ptr %object_s12826, i64 4  ; field
  %t17 = load ptr, ptr %t16  ; .Data
  %t18 = icmp eq ptr %t17, null
  br i1 %t18, label %L656, label %L657, !prof !0
L656:
  br label %L658
L658:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; access check (null dereference)
  unreachable
L657:
  %t20 = getelementptr i8, ptr %t17, i64 0  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %t20
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t23 = icmp eq ptr %a.data, null
  br i1 %t23, label %L659, label %L660
L660:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t29 = zext i32 %a1.first to i64
  %t30 = zext i32 %a1.last to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = icmp slt i64 %t34, 0
  %t36 = select i1 %t35, i64 0, i64 %t34
  %t37 = mul i64 %t36, 8  ; * element size
  %t38 = add i64 %t37, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__bucket_access, ptr %a.bounds, i64 %t38)
  br label %L659
L659:
  store {ptr, ptr} zeroinitializer, ptr %t20
  ; [turboada-runtime-legacy.ada:5328:11]
  ; IF statement
  ; -- evaluate condition
  %t40 = icmp ne i8 0, 0
  br i1 %t40, label %L662, label %L663  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L662:
  ; [turboada-runtime-legacy.ada:5328:29]
  ; CALL Free_Lock
  ; apply Free_Lock (procedure)
  %t42 = getelementptr i8, ptr %object_s12826, i64 4  ; field
  %t43 = load ptr, ptr %t42  ; .Data
  %t44 = icmp eq ptr %t43, null
  br i1 %t44, label %L664, label %L665, !prof !0
L664:
  br label %L658  ; access check (null dereference)
L665:
  %t45 = getelementptr i8, ptr %t43, i64 28  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t46 = load ptr, ptr %t45
  %t47 = icmp eq ptr %t46, null
  br i1 %t47, label %L666, label %L667
L667:
  call void @__ada_prot_finalize(ptr %t46)
  %t48 = add i64 0, 64  ; designated size
  call void @__ada_collection_free (ptr @__ada_pool.ada__containers__balanced_trees__lock_access, ptr %t46, i64 %t48)
  br label %L666
L666:
  store ptr null, ptr %t45
  br label %L661
L663:
  br label %L661
  ; -- END IF
L661:
  ; [turboada-runtime-legacy.ada:5329:11]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  %t50 = getelementptr i8, ptr %object_s12826, i64 4  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t51 = load ptr, ptr %t50
  %t52 = icmp eq ptr %t51, null
  br i1 %t52, label %L668, label %L669
L669:
  %t53 = add i64 0, 36  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__shared_access, ptr %t51, i64 %t53)
  br label %L668
L668:
  store ptr null, ptr %t50
  ret void
}


; Package body elaboration
define void @sparrow__http__limits__bucket_maps__core__table___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__first_s3502384298.elab  ; First body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__next_s4241558549.elab  ; Next body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__resize_s2714936982.elab  ; Resize body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__reserve_s2714936982.elab  ; Reserve body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__ready_s3025334830.elab  ; Ready body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__link_s3217539546.elab  ; Link body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__unlink_s3217539546.elab  ; Unlink body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__remove_s3217539546.elab  ; Remove body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__clear_s3170214075.elab  ; Clear body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__assign_s2267642585.elab  ; Assign body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__move_s2267642585.elab  ; Move body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__initialize_s3247733943.elab  ; Initialize body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__adjust_s3247733943.elab  ; Adjust body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__finalize_s3247733943.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table__search.elab  ; Search body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__table.elab  ; Table body elaborated
  ret void
}

  ; [turboada-runtime-legacy.ada:3072:7]
  ; CONST Empty_Map : ptr
@sparrow__http__limits__bucket_maps__core__empty_map = global [16 x i8] zeroinitializer, align 8
  ; [turboada-runtime-legacy.ada:3073:7]
  ; CONST No_Element : ptr
@sparrow__http__limits__bucket_maps__core__no_element = global [16 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Data
  ; [turboada-runtime-legacy.ada:5967:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr nonnull readonly dereferenceable(16) %p0) inlinehint nounwind uwtable {
entry:
  %container_s12872 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5967:79]
  ; RETURN from Data
  %t6 = getelementptr i8, ptr %container_s12872, i64 4  ; field
  %t7 = getelementptr i8, ptr %t6, i64 4  ; field
  %t8 = load ptr, ptr %t7  ; .Data
  ret ptr %t8
}


; ============================================================
; FUNCTION Lock
  ; [turboada-runtime-legacy.ada:5968:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr nonnull readonly dereferenceable(16) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L675, label %L674, !prof !1  ; stack extent probe
L674:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L675
L675:
  %container_s12874 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5968:67]
  ; RETURN from Lock
  ; apply Lock (function)
  ; apply Data (function)
  %t6 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12874)
  %t7 = call ptr @sparrow__http__limits__bucket_maps__core__table__lock_s4167643390(ptr %t6)
  ret ptr %t7
}


; ============================================================
; FUNCTION Lock
  ; [turboada-runtime-legacy.ada:5969:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__lock_s3919971034(ptr nonnull readonly dereferenceable(16) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L677, label %L676, !prof !1  ; stack extent probe
L676:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L677
L677:
  %position_s12876 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5969:69]
  ; RETURN from Lock
  ; apply Lock (function)
  %t6 = getelementptr i8, ptr %position_s12876, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Data
  %t8 = call ptr @sparrow__http__limits__bucket_maps__core__table__lock_s4167643390(ptr %t7)
  ret ptr %t8
}


; ============================================================
; FUNCTION Key_Of
  ; [turboada-runtime-legacy.ada:5970:7]
; ============================================================
define {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_of_s2218471898(ptr %p0) inlinehint {
entry:
  %node_s12878 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L679, label %L678, !prof !1  ; stack extent probe
L678:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L679
L679:
  store ptr %p0, ptr %node_s12878
  ; [turboada-runtime-legacy.ada:5970:88]
  ; RETURN from Key_Of
  ; apply Pointer (function)
  %t6 = load ptr, ptr %node_s12878
  %t7 = icmp eq ptr %t6, null
  br i1 %t7, label %L680, label %L681, !prof !0
L680:
  br label %L682
L682:
  %t8 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t8)  ; access check (null dereference)
  unreachable
L681:
  %t9 = getelementptr i8, ptr %t6, i64 12  ; field
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t11 = load {ptr, ptr}, ptr %t10  ; .Key
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %t13 = icmp eq ptr %a.data, null
  br i1 %t13, label %L683, label %L684, !prof !0
L683:
  br label %L682  ; access-to-object attribute prefix is null
L684:
  %t14 = load ptr, ptr %node_s12878
  %t15 = icmp eq ptr %t14, null
  br i1 %t15, label %L685, label %L686, !prof !0
L685:
  br label %L682  ; access check (null dereference)
L686:
  %t16 = getelementptr i8, ptr %t14, i64 12  ; field
  %t17 = getelementptr i8, ptr %t16, i64 0  ; field
  %t5 = getelementptr i8, ptr %t17, i64 0  ; 'Access
  %t18 = call {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__pointer_s4134151818(ptr %t5)
  ret {ptr, ptr} %t18
}


; ============================================================
; FUNCTION Element_Of
  ; [turboada-runtime-legacy.ada:5971:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__element_of_s2579531981(ptr %p0) inlinehint {
entry:
  %node_s12880 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L688, label %L687, !prof !1  ; stack extent probe
L687:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L688
L688:
  store ptr %p0, ptr %node_s12880
  ; [turboada-runtime-legacy.ada:5971:100]
  ; RETURN from Element_Of
  ; apply Pointer (function)
  %t6 = load ptr, ptr %node_s12880
  %t7 = icmp eq ptr %t6, null
  br i1 %t7, label %L689, label %L690, !prof !0
L689:
  br label %L691
L691:
  %t8 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t8)  ; access check (null dereference)
  unreachable
L690:
  %t9 = getelementptr i8, ptr %t6, i64 12  ; field
  %t10 = getelementptr i8, ptr %t9, i64 16  ; field
  %t11 = load ptr, ptr %t10  ; .Element
  %t12 = icmp eq ptr %t11, null
  br i1 %t12, label %L692, label %L693, !prof !0
L692:
  br label %L691  ; access-to-object attribute prefix is null
L693:
  %t13 = load ptr, ptr %node_s12880
  %t14 = icmp eq ptr %t13, null
  br i1 %t14, label %L694, label %L695, !prof !0
L694:
  br label %L691  ; access check (null dereference)
L695:
  %t15 = getelementptr i8, ptr %t13, i64 12  ; field
  %t16 = getelementptr i8, ptr %t15, i64 16  ; field
  %t5 = getelementptr i8, ptr %t16, i64 0  ; 'Access
  %t17 = call ptr @sparrow__http__limits__bucket_maps__elements__pointer_s2440070568(ptr %t5)
  ret ptr %t17
}


; ============================================================
; FUNCTION Equivalent
  ; [turboada-runtime-legacy.ada:5972:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__equivalent_s3547704765({ptr, ptr} %p0, ptr %p1) inlinehint {
entry:
  %key_s12882 = alloca {ptr, ptr}
  %node_s12883 = alloca ptr
  %t40 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L697, label %L696, !prof !1  ; stack extent probe
L696:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L697
L697:
  store {ptr, ptr} %p0, ptr %key_s12882
  store ptr %p1, ptr %node_s12883
  ; [turboada-runtime-legacy.ada:5972:99]
  ; RETURN from Equivalent
  ; apply Equivalent_Keys (function)
  ; apply Key_Of (function)
  %t5 = load ptr, ptr %node_s12883
  %t6 = call {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_of_s2218471898(ptr %t5)
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %t9 = icmp eq ptr %a.data, null
  br i1 %t9, label %L698, label %L699, !prof !0
L698:
  br label %L700
L700:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L699:
  %t11 = load {ptr, ptr}, ptr %key_s12882
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = sext i32 %a1.first to i64
  %t18 = sext i32 %a1.last to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %a.bounds.23 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.24 = getelementptr inbounds i32, ptr %a.bounds.23, i32 0
  %a1.first.25 = load i32, ptr %a1.first.addr.24
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.23, i32 1
  %a1.last.27 = load i32, ptr %a1.last.addr.26
  %t28 = sext i32 %a1.first.25 to i64
  %t29 = sext i32 %a1.last.27 to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = icmp eq i64 %t22, %t33
  %a.data.35 = extractvalue {ptr, ptr} %t6, 0
  %a.data.36 = extractvalue {ptr, ptr} %t11, 0
  %t37 = icmp eq i64 %t22, 0
  %t38 = icmp eq i64 %t33, 0
  %t39 = and i1 %t37, %t38
  store i1 %t34, ptr %t40
  br i1 %t34, label %L701, label %L702
L701:
  %t41 = call i32 @memcmp (ptr %a.data.35, ptr %a.data.36, i64 %t22)
  %t42 = icmp eq i32 %t41, 0
  store i1 %t42, ptr %t40
  br label %L702
L702:
  %t43 = load i1, ptr %t40
  %t44 = or i1 %t39, %t43
  %t45 = zext i1 %t44 to i8
  ret i8 %t45
}


; ============================================================
; FUNCTION Find
  ; [turboada-runtime-legacy.ada:5332:9]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__search__find_s2705207128(ptr %p0, {ptr, ptr} %p1) {
entry:
  %data_s12889 = alloca ptr
  %key_s12890 = alloca {ptr, ptr}
  %code_s12891 = alloca i32
  %node_s12892 = alloca ptr, align 8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L704, label %L703, !prof !1  ; stack extent probe
L703:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L704
L704:
  store ptr %p0, ptr %data_s12889
  store {ptr, ptr} %p1, ptr %key_s12890
  ; [turboada-runtime-legacy.ada:5333:11]
  ; CONST Code : i32
  ; apply Hash (function)
  %t5 = load {ptr, ptr}, ptr %key_s12890
  %t6 = call i32 @sparrow__strings__hash_s2236311633({ptr, ptr} %t5)
  store i32 %t6, ptr %code_s12891
  ; [turboada-runtime-legacy.ada:5334:11]
  ; VAR Node : ptr
  ; [turboada-runtime-legacy.ada:5334:34]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Length (function)
  %t7 = load ptr, ptr %data_s12889
  %t8 = call i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t7)
  %t9 = add i32 0, 0
  %t10 = icmp eq i32 %t8, %t9
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L706, label %L707  ; IF expression condition
L706:
  %t13 = inttoptr i64 0 to ptr
  br label %L708
L708:
  br label %L705
L707:
  %t14 = load ptr, ptr %data_s12889
  %t15 = icmp eq ptr %t14, null
  br i1 %t15, label %L709, label %L710, !prof !0
L709:
  br label %L711
L711:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; access check (null dereference)
  unreachable
L710:
  %t17 = getelementptr i8, ptr %t14, i64 0  ; field
  %t18 = load {ptr, ptr}, ptr %t17  ; .Buckets
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = icmp eq ptr %a.data, null
  br i1 %t25, label %L712, label %L713, !prof !0
L712:
  br label %L711  ; access check (null dereference)
L713:
  ; apply Slot (function)
  %t26 = load ptr, ptr %data_s12889
  %t27 = load i32, ptr %code_s12891
  %t28 = call i32 @sparrow__http__limits__bucket_maps__core__table__slot_s3264575279(ptr %t26, i32 %t27)
  %a.last = sext i32 %t28 to i64
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t30  ; index - first
  %t33 = sub i64 %t31, %t30
  %t34 = add i64 %t33, 1
  %t35 = icmp slt i64 %t34, 1
  %index.room = select i1 %t35, i64 0, i64 %t34  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L714, label %L715, !prof !0
L714:
  br label %L711  ; index check failed
L715:
  %t38 = sext i32 %t28 to i64
  %t39 = zext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t38, %t39  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr  ; A (I)
  br label %L716
L716:
  br label %L705
L705:
  %t43 = phi ptr [ %t13, %L708 ], [ %a.elt, %L716 ]
  store ptr %t43, ptr %node_s12892
  ; [turboada-runtime-legacy.ada:5336:13]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L717
  ; -- loop header (L717)
L717:
  ; -- WHILE condition
  %t45 = load ptr, ptr %node_s12892
  %t46 = inttoptr i64 0 to ptr
  %t47 = icmp ne ptr %t45, %t46
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Landthen_check722
Landthen_check722:
  br i1 %t49, label %Landthen_right720, label %Landthen_done721
Landthen_right720:
  %t50 = load ptr, ptr %node_s12892
  %t51 = icmp eq ptr %t50, null
  br i1 %t51, label %L723, label %L724, !prof !0
L723:
  br label %L711  ; access check (null dereference)
L724:
  %t52 = getelementptr i8, ptr %t50, i64 8  ; field
  %t53 = load i32, ptr %t52  ; .Hash
  %t54 = load i32, ptr %code_s12891
  %t55 = icmp eq i32 %t53, %t54
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br label %Landthen_check727
Landthen_check727:
  br i1 %t57, label %Landthen_right725, label %Landthen_done726
Landthen_right725:
  ; apply Equivalent (function)
  %t58 = load {ptr, ptr}, ptr %key_s12890
  %t59 = load ptr, ptr %node_s12892
  %t60 = call i8 @sparrow__http__limits__bucket_maps__core__equivalent_s3547704765({ptr, ptr} %t58, ptr %t59)
  %t61 = icmp ne i8 %t60, 0
  br label %Landthen_merge728
Landthen_merge728:
  br label %Landthen_done726
Landthen_done726:
  %t62 = phi i1 [ false, %Landthen_check727 ], [ %t61, %Landthen_merge728 ]
  %t63 = zext i1 %t62 to i8
  %t65 = icmp ne i8 %t63, 0
  %t66 = xor i1 %t65, 1
  %t64 = zext i1 %t66 to i8
  %t67 = icmp ne i8 %t64, 0
  br label %Landthen_merge729
Landthen_merge729:
  br label %Landthen_done721
Landthen_done721:
  %t68 = phi i1 [ false, %Landthen_check722 ], [ %t67, %Landthen_merge729 ]
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L718, label %L719  ; WHILE cond -> body/exit
  ; -- loop body (L718)
L718:
  ; [turboada-runtime-legacy.ada:5336:101]
  ; ASSIGN Node :=
  %t71 = load ptr, ptr %node_s12892
  %t72 = icmp eq ptr %t71, null
  br i1 %t72, label %L730, label %L731, !prof !0
L730:
  br label %L711  ; access check (null dereference)
L731:
  %t73 = getelementptr i8, ptr %t71, i64 0  ; field
  %t74 = load ptr, ptr %t73  ; .Next
  store ptr %t74, ptr %node_s12892  ; assignment
  ; -- back to loop header
  br label %L717
  ; -- END LOOP (L719)
L719:
  ; [turboada-runtime-legacy.ada:5337:13]
  ; RETURN from Find
  %t76 = load ptr, ptr %node_s12892
  ret ptr %t76
}


; Package body elaboration
define void @sparrow__http__limits__bucket_maps__core__search___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__search__find_s2705207128.elab  ; Find body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__search.elab  ; Search body elaborated
  ret void
}


; ============================================================
; PROCEDURE Dispose
  ; [turboada-runtime-legacy.ada:5974:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__dispose_s3341962273(ptr nonnull noalias dereferenceable(24) %p0) {
entry:
  %t7 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t12 = alloca ptr  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L735, label %L734, !prof !1  ; stack extent probe
L734:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L735
L735:
  %item_s12893 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5976:11]
  ; CALL Free
  ; apply Free (procedure)
  %t6 = getelementptr i8, ptr %item_s12893, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %t6
  store {ptr, ptr} %t8, ptr %t7  ; copy-in
  call void @sparrow__http__limits__bucket_maps__keys__free_s4119221449(ptr %t7)
  %t9 = load {ptr, ptr}, ptr %t7  ; copy-out
  store {ptr, ptr} %t9, ptr %t6  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:5977:11]
  ; CALL Free
  ; apply Free (procedure)
  %t11 = getelementptr i8, ptr %item_s12893, i64 16  ; field
  %t13 = load ptr, ptr %t11
  store ptr %t13, ptr %t12  ; copy-in
  call void @sparrow__http__limits__bucket_maps__elements__free_s3745614618(ptr %t12)
  %t14 = load ptr, ptr %t12  ; copy-out
  store ptr %t14, ptr %t11  ; OUT param copy-back
  ret void
}


; ============================================================
; FUNCTION Checked
  ; [turboada-runtime-legacy.ada:5979:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__checked_s4270204692(ptr nonnull readonly dereferenceable(16) %p0) inlinehint {
entry:
  %position_s12895 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5979:67]
  ; RETURN from Checked
  ; [turboada-runtime-legacy.ada:5979:67]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %position_s12895, i64 8  ; field
  %t7 = load ptr, ptr %t6  ; .Node
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp eq ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L739, label %L740  ; IF expression condition
L739:
  ; [turboada-runtime-legacy.ada:5979:96]
  ; RAISE expression constraint_error
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; raise expression
  unreachable
L741:
  %t13 = inttoptr i64 0 to ptr
  br label %L742
L742:
  br label %L738
L740:
  %t15 = getelementptr i8, ptr %position_s12895, i64 8  ; field
  %t16 = load ptr, ptr %t15  ; .Node
  br label %L743
L743:
  br label %L738
L738:
  %t17 = phi ptr [ %t13, %L742 ], [ %t16, %L743 ]
  ret ptr %t17
}


; ============================================================
; FUNCTION Checked
  ; [turboada-runtime-legacy.ada:5980:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__checked_s2447459780(ptr nonnull readonly dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L745, label %L744, !prof !1  ; stack extent probe
L744:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L745
L745:
  %container_s12897 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s12898 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5981:10]
  ; RETURN from Checked
  ; [turboada-runtime-legacy.ada:5981:10]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %position_s12898, i64 8  ; field
  %t7 = load ptr, ptr %t6  ; .Node
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp eq ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L747, label %L748  ; IF expression condition
L747:
  ; [turboada-runtime-legacy.ada:5981:39]
  ; RAISE expression constraint_error
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; raise expression
  unreachable
L749:
  %t13 = inttoptr i64 0 to ptr
  br label %L750
L750:
  br label %L746
L748:
  ; -- condition of arm #2
  %t15 = getelementptr i8, ptr %position_s12898, i64 0  ; field
  %t16 = load ptr, ptr %t15  ; .Data
  ; apply Data (function)
  %t18 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12897)
  %t19 = icmp ne ptr %t16, %t18
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L751, label %L752  ; IF expression condition
L751:
  ; [turboada-runtime-legacy.ada:5981:107]
  ; RAISE expression program_error
  %t22 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t22)  ; raise expression
  unreachable
L753:
  %t23 = inttoptr i64 0 to ptr
  br label %L754
L754:
  br label %L746
L752:
  %t25 = getelementptr i8, ptr %position_s12898, i64 8  ; field
  %t26 = load ptr, ptr %t25  ; .Node
  br label %L755
L755:
  br label %L746
L746:
  %t27 = phi ptr [ %t13, %L750 ], [ %t23, %L754 ], [ %t26, %L755 ]
  ret ptr %t27
}


; ============================================================
; FUNCTION Found
  ; [turboada-runtime-legacy.ada:5982:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__found_s3361585900(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %key_s12901 = alloca {ptr, ptr}
  %node_s12902 = alloca ptr, align 8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L757, label %L756, !prof !1  ; stack extent probe
L756:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L757
L757:
  %container_s12900 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12901
  ; [turboada-runtime-legacy.ada:5983:10]
  ; RETURN from Found
  ; [turboada-runtime-legacy.ada:5983:10]
  ; DECLARE expression
  ; [turboada-runtime-legacy.ada:5983:18]
  ; CONST Node : ptr
  ; apply Find (function)
  ; apply Data (function)
  %t6 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12900)
  %t7 = load {ptr, ptr}, ptr %key_s12901
  %t8 = call ptr @sparrow__http__limits__bucket_maps__core__search__find_s2705207128(ptr %t6, {ptr, ptr} %t7)
  store ptr %t8, ptr %node_s12902
  ; -- the value of the DECLARE expression
  ; [turboada-runtime-legacy.ada:5983:93]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t9 = load ptr, ptr %node_s12902
  %t10 = inttoptr i64 0 to ptr
  %t11 = icmp eq ptr %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L759, label %L760  ; IF expression condition
L759:
  ; [turboada-runtime-legacy.ada:5983:113]
  ; RAISE expression constraint_error
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; raise expression
  unreachable
L761:
  %t15 = inttoptr i64 0 to ptr
  br label %L762
L762:
  br label %L758
L760:
  %t16 = load ptr, ptr %node_s12902
  br label %L763
L763:
  br label %L758
L758:
  %t17 = phi ptr [ %t15, %L762 ], [ %t16, %L763 ]
  ret ptr %t17
}


; ============================================================
; FUNCTION Make
  ; [turboada-runtime-legacy.ada:5984:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__core__make_s2717467466(ptr %p0, ptr %p1) inlinehint nounwind uwtable {
entry:
  %data_s12904 = alloca ptr
  %node_s12905 = alloca ptr
  %t11 = alloca [16 x i8]  ; record aggregate
  store ptr %p0, ptr %data_s12904
  store ptr %p1, ptr %node_s12905
  ; [turboada-runtime-legacy.ada:5984:82]
  ; RETURN from Make
  ; [turboada-runtime-legacy.ada:5984:82]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load ptr, ptr %node_s12905
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp eq ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L767, label %L768  ; IF expression condition
L767:
  br label %L769
L769:
  br label %L766
L768:
  %t12 = getelementptr i8, ptr %t11, i64 0  ; field
  %t13 = load ptr, ptr %data_s12904
  store ptr %t13, ptr %t12
  %t14 = getelementptr i8, ptr %t11, i64 8  ; field
  %t15 = load ptr, ptr %node_s12905
  store ptr %t15, ptr %t14
  br label %L770
L770:
  br label %L766
L766:
  %t16 = phi ptr [ @sparrow__http__limits__bucket_maps__core__no_element, %L769 ], [ %t11, %L770 ]
  %t17 = load i128, ptr %t16, align 1  ; the result travels in registers
  ret i128 %t17
}


; ============================================================
; PROCEDURE Put
  ; [turboada-runtime-legacy.ada:5985:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__put_s3191461523(ptr %p0, ptr nonnull readonly dereferenceable(16) %p1) {
entry:
  %node_s12907 = alloca ptr
  %fresh_s12909 = alloca ptr, align 8
  %t12 = alloca ptr  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L772, label %L771, !prof !1  ; stack extent probe
L771:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L772
L772:
  store ptr %p0, ptr %node_s12907
  %new_item_s12908 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5986:9]
  ; CONST Fresh : ptr
  ; apply Store (function)
  %t6 = call ptr @sparrow__http__limits__bucket_maps__elements__store_s4130521261(ptr %new_item_s12908)
  store ptr %t6, ptr %fresh_s12909
  ; [turboada-runtime-legacy.ada:5988:11]
  ; CALL Free
  ; apply Free (procedure)
  %t7 = load ptr, ptr %node_s12907
  %t8 = icmp eq ptr %t7, null
  br i1 %t8, label %L773, label %L774, !prof !0
L773:
  br label %L775
L775:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L774:
  %t10 = getelementptr i8, ptr %t7, i64 12  ; field
  %t11 = getelementptr i8, ptr %t10, i64 16  ; field
  %t13 = load ptr, ptr %t11
  store ptr %t13, ptr %t12  ; copy-in
  call void @sparrow__http__limits__bucket_maps__elements__free_s3745614618(ptr %t12)
  %t14 = load ptr, ptr %t12  ; copy-out
  store ptr %t14, ptr %t11  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:5989:11]
  ; ASSIGN .Element :=
  %t15 = load ptr, ptr %node_s12907
  %t16 = icmp eq ptr %t15, null
  br i1 %t16, label %L776, label %L777, !prof !0
L776:
  br label %L775  ; access check (null dereference)
L777:
  %t17 = getelementptr i8, ptr %t15, i64 12  ; field
  %t18 = getelementptr i8, ptr %t17, i64 16  ; field
  %t19 = load ptr, ptr %fresh_s12909
  store ptr %t19, ptr %t18  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Put
  ; [turboada-runtime-legacy.ada:5991:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__put_s2397402565(ptr %p0, {ptr, ptr} %p1, ptr nonnull readonly dereferenceable(16) %p2) {
entry:
  %node_s12911 = alloca ptr
  %key_s12912 = alloca {ptr, ptr}
  %fresh_s12914 = alloca {ptr, ptr}
  %t12 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L779, label %L778, !prof !1  ; stack extent probe
L778:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L779
L779:
  store ptr %p0, ptr %node_s12911
  store {ptr, ptr} %p1, ptr %key_s12912
  %new_item_s12913 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5992:9]
  ; CONST Fresh : {ptr, ptr}
  ; apply Store (function)
  %t5 = load {ptr, ptr}, ptr %key_s12912
  %t6 = call {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__store_s2990097545({ptr, ptr} %t5)
  store {ptr, ptr} %t6, ptr %fresh_s12914
  ; [turboada-runtime-legacy.ada:5994:11]
  ; CALL Free
  ; apply Free (procedure)
  %t7 = load ptr, ptr %node_s12911
  %t8 = icmp eq ptr %t7, null
  br i1 %t8, label %L780, label %L781, !prof !0
L780:
  br label %L782
L782:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L781:
  %t10 = getelementptr i8, ptr %t7, i64 12  ; field
  %t11 = getelementptr i8, ptr %t10, i64 0  ; field
  %t13 = load {ptr, ptr}, ptr %t11
  store {ptr, ptr} %t13, ptr %t12  ; copy-in
  call void @sparrow__http__limits__bucket_maps__keys__free_s4119221449(ptr %t12)
  %t14 = load {ptr, ptr}, ptr %t12  ; copy-out
  store {ptr, ptr} %t14, ptr %t11  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:5995:11]
  ; ASSIGN .Key :=
  %t15 = load ptr, ptr %node_s12911
  %t16 = icmp eq ptr %t15, null
  br i1 %t16, label %L783, label %L784, !prof !0
L783:
  br label %L782  ; access check (null dereference)
L784:
  %t17 = getelementptr i8, ptr %t15, i64 12  ; field
  %t18 = getelementptr i8, ptr %t17, i64 0  ; field
  %t19 = load {ptr, ptr}, ptr %fresh_s12914
  store {ptr, ptr} %t19, ptr %t18  ; assignment
  ; [turboada-runtime-legacy.ada:5996:11]
  ; CALL Put
  ; apply Put (procedure)
  %t20 = load ptr, ptr %node_s12911
  call void @sparrow__http__limits__bucket_maps__core__put_s3191461523(ptr %t20, ptr %new_item_s12913)
  ret void
}


; ============================================================
; FUNCTION Has_Element
  ; [turboada-runtime-legacy.ada:5998:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__has_element_s3570158924(ptr nonnull readonly dereferenceable(16) %p0) inlinehint nounwind uwtable {
entry:
  %position_s12915 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5998:81]
  ; RETURN from Has_Element
  %t6 = getelementptr i8, ptr %position_s12915, i64 8  ; field
  %t7 = load ptr, ptr %t6  ; .Node
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp ne ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; FUNCTION Has_Element
  ; [turboada-runtime-legacy.ada:5999:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__has_element_s3828050460(ptr nonnull readonly dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L788, label %L787, !prof !1  ; stack extent probe
L787:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L788
L788:
  %container_s12916 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s12917 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:5999:106]
  ; RETURN from Has_Element
  %t6 = getelementptr i8, ptr %position_s12917, i64 8  ; field
  %t7 = load ptr, ptr %t6  ; .Node
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp ne ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check791
Landthen_check791:
  br i1 %t11, label %Landthen_right789, label %Landthen_done790
Landthen_right789:
  %t13 = getelementptr i8, ptr %position_s12917, i64 0  ; field
  %t14 = load ptr, ptr %t13  ; .Data
  ; apply Data (function)
  %t16 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12916)
  %t17 = icmp eq ptr %t14, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_merge792
Landthen_merge792:
  br label %Landthen_done790
Landthen_done790:
  %t20 = phi i1 [ false, %Landthen_check791 ], [ %t19, %Landthen_merge792 ]
  %t21 = zext i1 %t20 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t21
}


; ============================================================
; FUNCTION Matches
  ; [turboada-runtime-legacy.ada:6000:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__matches_s3572905879(ptr nonnull readonly dereferenceable(16) %p0, ptr %p1) inlinehint {
entry:
  %node_s12920 = alloca ptr
  %found_s12921 = alloca ptr, align 8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L794, label %L793, !prof !1  ; stack extent probe
L793:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L794
L794:
  %right_s12919 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store ptr %p1, ptr %node_s12920
  ; [turboada-runtime-legacy.ada:6001:10]
  ; RETURN from Matches
  ; [turboada-runtime-legacy.ada:6001:10]
  ; DECLARE expression
  ; [turboada-runtime-legacy.ada:6001:18]
  ; CONST Found : ptr
  ; apply Find (function)
  ; apply Data (function)
  %t6 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %right_s12919)
  ; apply Key_Of (function)
  %t7 = load ptr, ptr %node_s12920
  %t8 = call {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_of_s2218471898(ptr %t7)
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %t11 = icmp eq ptr %a.data, null
  br i1 %t11, label %L795, label %L796, !prof !0
L795:
  br label %L797
L797:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; access check (null dereference)
  unreachable
L796:
  %t13 = call ptr @sparrow__http__limits__bucket_maps__core__search__find_s2705207128(ptr %t6, {ptr, ptr} %t8)
  store ptr %t13, ptr %found_s12921
  ; -- the value of the DECLARE expression
  %t14 = load ptr, ptr %found_s12921
  %t15 = inttoptr i64 0 to ptr
  %t16 = icmp ne ptr %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Landthen_check800
Landthen_check800:
  br i1 %t18, label %Landthen_right798, label %Landthen_done799
Landthen_right798:
  ; apply Element_Of (function)
  %t19 = load ptr, ptr %found_s12921
  %t20 = call ptr @sparrow__http__limits__bucket_maps__core__element_of_s2579531981(ptr %t19)
  %t22 = icmp eq ptr %t20, null
  br i1 %t22, label %L801, label %L802, !prof !0
L801:
  br label %L797  ; access check (null dereference)
L802:
  ; apply Element_Of (function)
  %t23 = load ptr, ptr %node_s12920
  %t24 = call ptr @sparrow__http__limits__bucket_maps__core__element_of_s2579531981(ptr %t23)
  %t26 = icmp eq ptr %t24, null
  br i1 %t26, label %L803, label %L804, !prof !0
L803:
  br label %L797  ; access check (null dereference)
L804:
  %t27 = call i8 @sparrow__http__limits___3d_s3257194230(ptr %t20, ptr %t24)
  %t28 = icmp ne i8 %t27, 0
  br label %Landthen_merge805
Landthen_merge805:
  br label %Landthen_done799
Landthen_done799:
  %t29 = phi i1 [ false, %Landthen_check800 ], [ %t28, %Landthen_merge805 ]
  %t30 = zext i1 %t29 to i8
  ret i8 %t30
}


; ============================================================
; FUNCTION =
  ; [turboada-runtime-legacy.ada:6002:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core___3d_s3489441104(ptr nonnull readonly dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [16 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_2
  %t13 = load i64, ptr @__rt_cbnd_2
  store i64 %t13, ptr %t12
  %t17 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_3
  %t18 = load i64, ptr @__rt_cbnd_3
  store i64 %t18, ptr %t17
  %held_s12924 = alloca [18 x i8], align 8  ; record type
  %t51 = alloca ptr
  %t54 = alloca i8
  %t57 = alloca ptr
  %t60 = alloca i8
  %node_s12925 = alloca ptr, align 8
  %t81 = alloca ptr
  %t107 = alloca ptr
  %t125 = alloca ptr
  %t140 = alloca ptr
  %t150 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L807, label %L806, !prof !1  ; stack extent probe
L806:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L807
L807:
  %left_s12922 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %right_s12923 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L808
L810:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L809
L808:
  ; [turboada-runtime-legacy.ada:6003:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %left_s12922)
          to label %L812 unwind label %L811
L812:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_2
  store i64 %t11, ptr %t12
  ; apply Lock (function)
  %t15 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %right_s12923)
          to label %L813 unwind label %L811
L813:
  %t16 = ptrtoint ptr %t15 to i64
  store i64 %t16, ptr @__rt_cbnd_3
  store i64 %t16, ptr %t17
  %t19 = getelementptr i8, ptr %held_s12924, i64 0
  call void @llvm.memset.p0.i64(ptr %t19, i8 0, i64 18, i1 false)  ; cleared
  %t20 = getelementptr i8, ptr %held_s12924, i64 0
  %t21 = load i64, ptr %t12
  %t22 = inttoptr i64 %t21 to ptr
  %t23 = getelementptr i8, ptr %t20, i64 0  ; field
  store ptr %t22, ptr %t23  ; .Lock
  %t27 = sext i8 1 to i32
  %t28 = icmp sge i32 %t27, 0
  %t29 = icmp sle i32 %t27, 2
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L815, label %L814, !prof !1
L814:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  %t32 = inttoptr i64 %t31 to ptr
  store ptr %t32, ptr @__current_exception  ; bound check
  %t33 = load ptr, ptr @__pending_detail
  store ptr %t33, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L810
L815:
  %t34 = getelementptr i8, ptr %t20, i64 8  ; field
  store i8 1, ptr %t34  ; .Mode
  %t35 = load i64, ptr %t17
  %t36 = inttoptr i64 %t35 to ptr
  %t37 = getelementptr i8, ptr %t20, i64 9  ; field
  store ptr %t36, ptr %t37  ; .Other
  %t41 = sext i8 1 to i32
  %t42 = icmp sge i32 %t41, 0
  %t43 = icmp sle i32 %t41, 2
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L817, label %L816, !prof !1
L816:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  %t46 = inttoptr i64 %t45 to ptr
  store ptr %t46, ptr @__current_exception  ; bound check
  %t47 = load ptr, ptr @__pending_detail
  store ptr %t47, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L810
L817:
  %t48 = getelementptr i8, ptr %t20, i64 17  ; field
  store i8 1, ptr %t48  ; .Other_Mode
  %t49 = getelementptr i8, ptr %t20, i64 0  ; field
  %t50 = load ptr, ptr %t49  ; .Lock
  store ptr %t50, ptr %t51
  %t52 = getelementptr i8, ptr %t20, i64 8  ; field
  %t53 = load i8, ptr %t52  ; .Mode
  store i8 %t53, ptr %t54
  %t55 = getelementptr i8, ptr %t20, i64 9  ; field
  %t56 = load ptr, ptr %t55  ; .Other
  store ptr %t56, ptr %t57
  %t58 = getelementptr i8, ptr %t20, i64 17  ; field
  %t59 = load i8, ptr %t58  ; .Other_Mode
  store i8 %t59, ptr %t60
  %t61 = getelementptr i8, ptr %t20, i64 0  ; Lock disc bind
  %t62 = getelementptr i8, ptr %t20, i64 8  ; Mode disc bind
  %t63 = getelementptr i8, ptr %t20, i64 9  ; Other disc bind
  %t64 = getelementptr i8, ptr %t20, i64 17  ; Other_Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.initialize(ptr %held_s12924)
          to label %L818 unwind label %L811
L818:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6004:9]
  ; VAR Node : ptr
  ; apply First (function)
  ; apply Data (function)
  %t67 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %left_s12922)
          to label %L819 unwind label %L811
L819:
  %t68 = add i32 0, 0
  %t69 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__first_s3502384298(ptr %t67, i32 %t68)
          to label %L820 unwind label %L811
L820:
  store ptr %t69, ptr %node_s12925
  ; [turboada-runtime-legacy.ada:6006:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  ; apply Data (function)
  %t71 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %left_s12922)
          to label %L822 unwind label %L811
L822:
  %t72 = invoke i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t71)
          to label %L823 unwind label %L811
L823:
  ; apply Length (function)
  ; apply Data (function)
  %t74 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %right_s12923)
          to label %L824 unwind label %L811
L824:
  %t75 = invoke i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t74)
          to label %L825 unwind label %L811
L825:
  %t76 = icmp ne i32 %t72, %t75
  %t77 = zext i1 %t76 to i8
  %t78 = icmp ne i8 %t77, 0
  br i1 %t78, label %L826, label %L827  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L826:
  ; [turboada-runtime-legacy.ada:6006:65]
  ; RETURN from =
  ; bound check omitted: the operands confine the value to BOOLEAN
  %t80 = call ptr @__ada_master_current()
  store ptr %t80, ptr %t81
  br label %L828
L830:
  %t82 = load ptr, ptr %t81
  call void @__ada_master_unwind(ptr %t82)
  br label %L829
L828:
  br label %L832
L832:
  %t83 = load i32, ptr %t5
  switch i32 %t83, label %L833 [ i32 1, label %L834 ]
L834:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s12924)
          to label %L835 unwind label %L831
L835:
  br label %L832
L831:
  %t86 = landingpad { ptr, i32 }
          cleanup
  br label %L830
L829:
  store i8 1, ptr @__finalize_failed
  br label %L832
L833:
  %t87 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t88 = icmp ne i8 %t87, 0
  br i1 %t88, label %L836, label %L837, !prof !0
L836:
  %t89 = ptrtoint ptr @__exc.program_error to i64
  %t90 = inttoptr i64 %t89 to ptr
  store ptr %t90, ptr @__current_exception  ; a Finalize propagated an exception
  %t91 = load ptr, ptr @__pending_detail
  store ptr %t91, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L810
L837:
  ret i8 0
L827:
  br label %L821
  ; -- END IF
L821:
  ; [turboada-runtime-legacy.ada:6007:11]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L838
  ; -- loop header (L838)
L838:
  ; -- WHILE condition
  %t93 = load ptr, ptr %node_s12925
  %t94 = inttoptr i64 0 to ptr
  %t95 = icmp ne ptr %t93, %t94
  %t96 = zext i1 %t95 to i8
  %t97 = icmp ne i8 %t96, 0
  br i1 %t97, label %L839, label %L840  ; WHILE cond -> body/exit
  ; -- loop body (L839)
L839:
  ; [turboada-runtime-legacy.ada:6008:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Matches (function)
  %t99 = load ptr, ptr %node_s12925
  %t100 = invoke i8 @sparrow__http__limits__bucket_maps__core__matches_s3572905879(ptr %right_s12923, ptr %t99)
          to label %L842 unwind label %L811
L842:
  %t102 = icmp ne i8 %t100, 0
  %t103 = xor i1 %t102, 1
  %t101 = zext i1 %t103 to i8
  %t104 = icmp ne i8 %t101, 0
  br i1 %t104, label %L843, label %L844  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L843:
  ; [turboada-runtime-legacy.ada:6008:47]
  ; RETURN from =
  ; bound check omitted: the operands confine the value to BOOLEAN
  %t106 = call ptr @__ada_master_current()
  store ptr %t106, ptr %t107
  br label %L845
L847:
  %t108 = load ptr, ptr %t107
  call void @__ada_master_unwind(ptr %t108)
  br label %L846
L845:
  br label %L849
L849:
  %t109 = load i32, ptr %t5
  switch i32 %t109, label %L850 [ i32 1, label %L851 ]
L851:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s12924)
          to label %L852 unwind label %L848
L852:
  br label %L849
L848:
  %t112 = landingpad { ptr, i32 }
          cleanup
  br label %L847
L846:
  store i8 1, ptr @__finalize_failed
  br label %L849
L850:
  %t113 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t114 = icmp ne i8 %t113, 0
  br i1 %t114, label %L853, label %L854, !prof !0
L853:
  %t115 = ptrtoint ptr @__exc.program_error to i64
  %t116 = inttoptr i64 %t115 to ptr
  store ptr %t116, ptr @__current_exception  ; a Finalize propagated an exception
  %t117 = load ptr, ptr @__pending_detail
  store ptr %t117, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L810
L854:
  ret i8 0
L844:
  br label %L841
  ; -- END IF
L841:
  ; [turboada-runtime-legacy.ada:6009:13]
  ; ASSIGN Node :=
  ; apply Next (function)
  ; apply Data (function)
  %t119 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %left_s12922)
          to label %L855 unwind label %L811
L855:
  %t120 = load ptr, ptr %node_s12925
  %t121 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__next_s4241558549(ptr %t119, ptr %t120)
          to label %L856 unwind label %L811
L856:
  store ptr %t121, ptr %node_s12925  ; assignment
  ; -- back to loop header
  br label %L838
  ; -- END LOOP (L840)
L840:
  ; [turboada-runtime-legacy.ada:6011:11]
  ; RETURN from =
  ; bound check omitted: the operands confine the value to BOOLEAN
  %t124 = call ptr @__ada_master_current()
  store ptr %t124, ptr %t125
  br label %L857
L859:
  %t126 = load ptr, ptr %t125
  call void @__ada_master_unwind(ptr %t126)
  br label %L858
L857:
  br label %L861
L861:
  %t127 = load i32, ptr %t5
  switch i32 %t127, label %L862 [ i32 1, label %L863 ]
L863:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s12924)
          to label %L864 unwind label %L860
L864:
  br label %L861
L860:
  %t130 = landingpad { ptr, i32 }
          cleanup
  br label %L859
L858:
  store i8 1, ptr @__finalize_failed
  br label %L861
L862:
  %t131 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t132 = icmp ne i8 %t131, 0
  br i1 %t132, label %L865, label %L866, !prof !0
L865:
  %t133 = ptrtoint ptr @__exc.program_error to i64
  %t134 = inttoptr i64 %t133 to ptr
  store ptr %t134, ptr @__current_exception  ; a Finalize propagated an exception
  %t135 = load ptr, ptr @__pending_detail
  store ptr %t135, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L810
L866:
  ret i8 1
L811:
  %t136 = landingpad { ptr, i32 }
          cleanup
  br label %L810
L809:
  %t137 = call i64 @__ada_current_exception()
  %t138 = load ptr, ptr @__reported_detail
  %t139 = call ptr @__ada_master_current()
  store ptr %t139, ptr %t140
  br label %L868
L870:
  %t141 = load ptr, ptr %t140
  call void @__ada_master_unwind(ptr %t141)
  br label %L869
L868:
  br label %L872
L872:
  %t142 = load i32, ptr %t5
  switch i32 %t142, label %L873 [ i32 1, label %L874 ]
L874:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s12924)
          to label %L875 unwind label %L871
L875:
  br label %L872
L871:
  %t145 = landingpad { ptr, i32 }
          cleanup
  br label %L870
L869:
  store i8 1, ptr @__finalize_failed
  br label %L872
L873:
  %t146 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t147 = icmp ne i8 %t146, 0
  br i1 %t147, label %L876, label %L877, !prof !0
L876:
  br label %L878
L878:
  %t148 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t148)  ; a Finalize propagated an exception
  unreachable
L877:
  store ptr %t138, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t137)  ; propagates after finalization
  unreachable
L867:
  %t149 = call ptr @__ada_master_current()
  store ptr %t149, ptr %t150
  br label %L879
L881:
  %t151 = load ptr, ptr %t150
  call void @__ada_master_unwind(ptr %t151)
  br label %L880
L879:
  br label %L883
L883:
  %t152 = load i32, ptr %t5
  switch i32 %t152, label %L884 [ i32 1, label %L885 ]
L885:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s12924)
          to label %L886 unwind label %L882
L886:
  br label %L883
L882:
  %t155 = landingpad { ptr, i32 }
          cleanup
  br label %L881
L880:
  store i8 1, ptr @__finalize_failed
  br label %L883
L884:
  %t156 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L887, label %L888, !prof !0
L887:
  br label %L878  ; a Finalize propagated an exception
L888:
  br label %L878  ; missing return
}


; ============================================================
; FUNCTION Tampering_With_Cursors_Prohibited
  ; [turboada-runtime-legacy.ada:6013:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__tampering_with_cursors_prohibited_s2742487744(ptr nonnull readonly dereferenceable(16) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L890, label %L889, !prof !1  ; stack extent probe
L889:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L890
L890:
  %container_s12926 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6013:106]
  ; RETURN from Tampering_With_Cursors_Prohibited
  ; apply Cursors_Prohibited (function)
  ; apply Counts (function)
  ; apply Data (function)
  %t6 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12926)
  %t7 = call ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t6)
  %t8 = call i8 @ada__containers__balanced_trees__cursors_prohibited_s3050149006(ptr %t7)
  ret i8 %t8
}


; ============================================================
; FUNCTION Tampering_With_Elements_Prohibited
  ; [turboada-runtime-legacy.ada:6014:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__tampering_with_elements_prohibited_s2742487744(ptr nonnull readonly dereferenceable(16) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L892, label %L891, !prof !1  ; stack extent probe
L891:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L892
L892:
  %container_s12927 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6014:108]
  ; RETURN from Tampering_With_Elements_Prohibited
  ; apply Elements_Prohibited (function)
  ; apply Counts (function)
  ; apply Data (function)
  %t6 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12927)
  %t7 = call ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t6)
  %t8 = call i8 @ada__containers__balanced_trees__elements_prohibited_s3050149006(ptr %t7)
  ret i8 %t8
}


; ============================================================
; FUNCTION Empty
  ; [turboada-runtime-legacy.ada:6015:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__empty_s3513639049(i32 %p0, i32 %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %capacity_s12928 = alloca i32
  %limit_s12929 = alloca i32
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t11 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_4
  %t12 = load i64, ptr @__rt_cbnd_4
  store i64 %t12, ptr %t11
  %result_s12930 = alloca [16 x i8], align 8  ; record type
  %t28 = alloca i32
  %t36 = alloca ptr  ; copy-in/copy-out temp
  %t44 = alloca ptr
  %t56 = alloca ptr
  %t66 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L894, label %L893, !prof !1  ; stack extent probe
L893:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L894
L894:
  store i32 %p0, ptr %capacity_s12928
  store i32 %p1, ptr %limit_s12929
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L895
L897:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L896
L895:
  ; [turboada-runtime-legacy.ada:6016:9]
  ; VAR Result : ptr
  %t9 = load i32, ptr %limit_s12929
  %t10 = sext i32 %t9 to i64
  store i64 %t10, ptr @__rt_cbnd_4
  store i64 %t10, ptr %t11
  %t13 = getelementptr i8, ptr %result_s12930, i64 0
  call void @llvm.memset.p0.i64(ptr %t13, i8 0, i64 16, i1 false)  ; cleared
  %t14 = getelementptr i8, ptr %result_s12930, i64 0
  %t15 = load i64, ptr %t11
  %t16 = trunc i64 %t15 to i32
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L900, label %L899, !prof !1
L899:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  %t23 = inttoptr i64 %t22 to ptr
  store ptr %t23, ptr @__current_exception  ; bound check
  %t24 = load ptr, ptr @__pending_detail
  store ptr %t24, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L897
L900:
  %t25 = getelementptr i8, ptr %t14, i64 0  ; field
  store i32 %t16, ptr %t25  ; .Limit
  %t26 = getelementptr i8, ptr %t14, i64 0  ; field
  %t27 = load i32, ptr %t26  ; .Limit
  store i32 %t27, ptr %t28
  %t29 = getelementptr i8, ptr %t14, i64 0  ; Limit disc bind
  %t30 = getelementptr i8, ptr %t14, i64 4  ; Guard
  call void @llvm.memset.p0.i64(ptr %t30, i8 0, i64 12, i1 false)  ; access subcomponents default to null
  invoke void @sparrow__http__limits__bucket_maps__core__map.initialize(ptr %result_s12930)
          to label %L901 unwind label %L898
L901:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6018:11]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t34 = getelementptr i8, ptr %result_s12930, i64 4  ; field
  %t35 = getelementptr i8, ptr %t34, i64 4  ; field
  %t37 = load ptr, ptr %t35
  store ptr %t37, ptr %t36  ; copy-in
  %t38 = load i32, ptr %capacity_s12928
  invoke void @sparrow__http__limits__bucket_maps__core__table__reserve_s2714936982(ptr %t36, i32 %t38)
          to label %L902 unwind label %L898
L902:
  %t39 = load ptr, ptr %t36  ; copy-out
  store ptr %t39, ptr %t35  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:6019:11]
  ; RETURN from Empty
  %t40 = invoke ptr @__ada_sec_stack_alloc(i64 16)  ; the result, built where it is returned
          to label %L903 unwind label %L898
L903:
  call void @llvm.memcpy.p0.p0.i64(ptr %t40, ptr %result_s12930, i64 16, i1 false)  ; record return copy
  %t43 = call ptr @__ada_master_current()
  store ptr %t43, ptr %t44
  br label %L904
L906:
  %t45 = load ptr, ptr %t44
  call void @__ada_master_unwind(ptr %t45)
  br label %L905
L904:
  br label %L908
L908:
  %t46 = load i32, ptr %t5
  switch i32 %t46, label %L909 [ i32 1, label %L910 ]
L910:
  store i32 0, ptr %t5
  br label %L908
L905:
  store i8 1, ptr @__finalize_failed
  br label %L908
L909:
  %t47 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L911, label %L912, !prof !0
L911:
  %t49 = ptrtoint ptr @__exc.program_error to i64
  %t50 = inttoptr i64 %t49 to ptr
  store ptr %t50, ptr @__current_exception  ; a Finalize propagated an exception
  %t51 = load ptr, ptr @__pending_detail
  store ptr %t51, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L897
L912:
  ret ptr %t40
L898:
  %t52 = landingpad { ptr, i32 }
          cleanup
  br label %L897
L896:
  %t53 = call i64 @__ada_current_exception()
  %t54 = load ptr, ptr @__reported_detail
  %t55 = call ptr @__ada_master_current()
  store ptr %t55, ptr %t56
  br label %L914
L916:
  %t57 = load ptr, ptr %t56
  call void @__ada_master_unwind(ptr %t57)
  br label %L915
L914:
  br label %L918
L918:
  %t58 = load i32, ptr %t5
  switch i32 %t58, label %L919 [ i32 1, label %L920 ]
L920:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__map.finalize(ptr %result_s12930)
          to label %L921 unwind label %L917
L921:
  br label %L918
L917:
  %t61 = landingpad { ptr, i32 }
          cleanup
  br label %L916
L915:
  store i8 1, ptr @__finalize_failed
  br label %L918
L919:
  %t62 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L922, label %L923, !prof !0
L922:
  br label %L924
L924:
  %t64 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t64)  ; a Finalize propagated an exception
  unreachable
L923:
  store ptr %t54, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t53)  ; propagates after finalization
  unreachable
L913:
  %t65 = call ptr @__ada_master_current()
  store ptr %t65, ptr %t66
  br label %L925
L927:
  %t67 = load ptr, ptr %t66
  call void @__ada_master_unwind(ptr %t67)
  br label %L926
L925:
  br label %L929
L929:
  %t68 = load i32, ptr %t5
  switch i32 %t68, label %L930 [ i32 1, label %L931 ]
L931:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__map.finalize(ptr %result_s12930)
          to label %L932 unwind label %L928
L932:
  br label %L929
L928:
  %t71 = landingpad { ptr, i32 }
          cleanup
  br label %L927
L926:
  store i8 1, ptr @__finalize_failed
  br label %L929
L930:
  %t72 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L933, label %L934, !prof !0
L933:
  br label %L924  ; a Finalize propagated an exception
L934:
  br label %L924  ; missing return
}


; ============================================================
; FUNCTION Capacity
  ; [turboada-runtime-legacy.ada:6021:7]
; ============================================================
define i32 @sparrow__http__limits__bucket_maps__core__capacity_s3375685480(ptr nonnull readonly dereferenceable(16) %p0) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_5
  %t13 = load i64, ptr @__rt_cbnd_5
  store i64 %t13, ptr %t12
  %held_s12932 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t46 = alloca ptr
  %t56 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L936, label %L935, !prof !1  ; stack extent probe
L935:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L936
L936:
  %container_s12931 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6021:65]
  ; RETURN from Capacity
  ; [turboada-runtime-legacy.ada:6021:65]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L937
L939:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L938
L937:
  ; [turboada-runtime-legacy.ada:6021:73]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12931)
          to label %L941 unwind label %L940
L941:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_5
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12932, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12932, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L943, label %L942, !prof !1
L942:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L939
L943:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12932)
          to label %L944 unwind label %L940
L944:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Buckets (function)
  ; apply Data (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12931)
          to label %L945 unwind label %L940
L945:
  %t41 = invoke i32 @sparrow__http__limits__bucket_maps__core__table__buckets_s2322600424(ptr %t40)
          to label %L946 unwind label %L940
L946:
  br label %L947
L940:
  %t42 = landingpad { ptr, i32 }
          cleanup
  br label %L939
L938:
  %t43 = call i64 @__ada_current_exception()
  %t44 = load ptr, ptr @__reported_detail
  %t45 = call ptr @__ada_master_current()
  store ptr %t45, ptr %t46
  br label %L948
L950:
  %t47 = load ptr, ptr %t46
  call void @__ada_master_unwind(ptr %t47)
  br label %L949
L948:
  br label %L952
L952:
  %t48 = load i32, ptr %t5
  switch i32 %t48, label %L953 [ i32 1, label %L954 ]
L954:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12932)
          to label %L955 unwind label %L951
L955:
  br label %L952
L951:
  %t51 = landingpad { ptr, i32 }
          cleanup
  br label %L950
L949:
  store i8 1, ptr @__finalize_failed
  br label %L952
L953:
  %t52 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L956, label %L957, !prof !0
L956:
  br label %L958
L958:
  %t54 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t54)  ; a Finalize propagated an exception
  unreachable
L957:
  store ptr %t44, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t43)  ; propagates after finalization
  unreachable
L947:
  %t55 = call ptr @__ada_master_current()
  store ptr %t55, ptr %t56
  br label %L959
L961:
  %t57 = load ptr, ptr %t56
  call void @__ada_master_unwind(ptr %t57)
  br label %L960
L959:
  br label %L963
L963:
  %t58 = load i32, ptr %t5
  switch i32 %t58, label %L964 [ i32 1, label %L965 ]
L965:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12932)
          to label %L966 unwind label %L962
L966:
  br label %L963
L962:
  %t61 = landingpad { ptr, i32 }
          cleanup
  br label %L961
L960:
  store i8 1, ptr @__finalize_failed
  br label %L963
L964:
  %t62 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L967, label %L968, !prof !0
L967:
  br label %L958  ; a Finalize propagated an exception
L968:
  ret i32 %t41
}


; ============================================================
; PROCEDURE Reserve_Capacity
  ; [turboada-runtime-legacy.ada:6022:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__reserve_capacity_s2172744402(ptr nonnull noalias dereferenceable(16) %p0, i32 %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %capacity_s12934 = alloca i32
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_6
  %t13 = load i64, ptr @__rt_cbnd_6
  store i64 %t13, ptr %t12
  %held_s12935 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t52 = alloca ptr  ; copy-in/copy-out temp
  %t60 = alloca ptr
  %t70 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L970, label %L969, !prof !1  ; stack extent probe
L969:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L970
L970:
  %container_s12933 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %capacity_s12934
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L971
L973:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L972
L971:
  ; [turboada-runtime-legacy.ada:6023:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12933)
          to label %L975 unwind label %L974
L975:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_6
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12935, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12935, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L977, label %L976, !prof !1
L976:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L973
L977:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12935)
          to label %L978 unwind label %L974
L978:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6025:11]
  ; IF statement
  ; -- evaluate condition
  %t39 = load i32, ptr %capacity_s12934
  %t41 = getelementptr i8, ptr %container_s12933, i64 0  ; field
  %t42 = load i32, ptr %t41  ; .Limit
  %t43 = icmp sgt i32 %t39, %t42
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br i1 %t45, label %L980, label %L981  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L980:
  ; [turboada-runtime-legacy.ada:6025:46]
  ; RAISE ada__containers__capacity_error
  %t46 = ptrtoint ptr @__exc.ada__containers__capacity_error to i64
  %t47 = inttoptr i64 %t46 to ptr
  store ptr %t47, ptr @__current_exception  ; raise statement
  %t48 = load ptr, ptr @__pending_detail
  store ptr %t48, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L973
L981:
  br label %L979
  ; -- END IF
L979:
  ; [turboada-runtime-legacy.ada:6026:11]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t50 = getelementptr i8, ptr %container_s12933, i64 4  ; field
  %t51 = getelementptr i8, ptr %t50, i64 4  ; field
  %t53 = load ptr, ptr %t51
  store ptr %t53, ptr %t52  ; copy-in
  %t54 = load i32, ptr %capacity_s12934
  invoke void @sparrow__http__limits__bucket_maps__core__table__reserve_s2714936982(ptr %t52, i32 %t54)
          to label %L982 unwind label %L974
L982:
  %t55 = load ptr, ptr %t52  ; copy-out
  store ptr %t55, ptr %t51  ; OUT param copy-back
  br label %L983
L974:
  %t56 = landingpad { ptr, i32 }
          cleanup
  br label %L973
L972:
  %t57 = call i64 @__ada_current_exception()
  %t58 = load ptr, ptr @__reported_detail
  %t59 = call ptr @__ada_master_current()
  store ptr %t59, ptr %t60
  br label %L984
L986:
  %t61 = load ptr, ptr %t60
  call void @__ada_master_unwind(ptr %t61)
  br label %L985
L984:
  br label %L988
L988:
  %t62 = load i32, ptr %t5
  switch i32 %t62, label %L989 [ i32 1, label %L990 ]
L990:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12935)
          to label %L991 unwind label %L987
L991:
  br label %L988
L987:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L986
L985:
  store i8 1, ptr @__finalize_failed
  br label %L988
L989:
  %t66 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L992, label %L993, !prof !0
L992:
  br label %L994
L994:
  %t68 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t68)  ; a Finalize propagated an exception
  unreachable
L993:
  store ptr %t58, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t57)  ; propagates after finalization
  unreachable
L983:
  %t69 = call ptr @__ada_master_current()
  store ptr %t69, ptr %t70
  br label %L995
L997:
  %t71 = load ptr, ptr %t70
  call void @__ada_master_unwind(ptr %t71)
  br label %L996
L995:
  br label %L999
L999:
  %t72 = load i32, ptr %t5
  switch i32 %t72, label %L1000 [ i32 1, label %L1001 ]
L1001:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12935)
          to label %L1002 unwind label %L998
L1002:
  br label %L999
L998:
  %t75 = landingpad { ptr, i32 }
          cleanup
  br label %L997
L996:
  store i8 1, ptr @__finalize_failed
  br label %L999
L1000:
  %t76 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t77 = icmp ne i8 %t76, 0
  br i1 %t77, label %L1003, label %L1004, !prof !0
L1003:
  br label %L994  ; a Finalize propagated an exception
L1004:
  ret void
}


; ============================================================
; FUNCTION Length
  ; [turboada-runtime-legacy.ada:6028:7]
; ============================================================
define i32 @sparrow__http__limits__bucket_maps__core__length_s3375685480(ptr nonnull readonly dereferenceable(16) %p0) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_7
  %t13 = load i64, ptr @__rt_cbnd_7
  store i64 %t13, ptr %t12
  %held_s12937 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t46 = alloca ptr
  %t56 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1006, label %L1005, !prof !1  ; stack extent probe
L1005:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1006
L1006:
  %container_s12936 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6028:63]
  ; RETURN from Length
  ; [turboada-runtime-legacy.ada:6028:63]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1007
L1009:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1008
L1007:
  ; [turboada-runtime-legacy.ada:6028:71]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12936)
          to label %L1011 unwind label %L1010
L1011:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_7
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12937, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12937, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1013, label %L1012, !prof !1
L1012:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1009
L1013:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12937)
          to label %L1014 unwind label %L1010
L1014:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Length (function)
  ; apply Data (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12936)
          to label %L1015 unwind label %L1010
L1015:
  %t41 = invoke i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t40)
          to label %L1016 unwind label %L1010
L1016:
  br label %L1017
L1010:
  %t42 = landingpad { ptr, i32 }
          cleanup
  br label %L1009
L1008:
  %t43 = call i64 @__ada_current_exception()
  %t44 = load ptr, ptr @__reported_detail
  %t45 = call ptr @__ada_master_current()
  store ptr %t45, ptr %t46
  br label %L1018
L1020:
  %t47 = load ptr, ptr %t46
  call void @__ada_master_unwind(ptr %t47)
  br label %L1019
L1018:
  br label %L1022
L1022:
  %t48 = load i32, ptr %t5
  switch i32 %t48, label %L1023 [ i32 1, label %L1024 ]
L1024:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12937)
          to label %L1025 unwind label %L1021
L1025:
  br label %L1022
L1021:
  %t51 = landingpad { ptr, i32 }
          cleanup
  br label %L1020
L1019:
  store i8 1, ptr @__finalize_failed
  br label %L1022
L1023:
  %t52 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L1026, label %L1027, !prof !0
L1026:
  br label %L1028
L1028:
  %t54 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t54)  ; a Finalize propagated an exception
  unreachable
L1027:
  store ptr %t44, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t43)  ; propagates after finalization
  unreachable
L1017:
  %t55 = call ptr @__ada_master_current()
  store ptr %t55, ptr %t56
  br label %L1029
L1031:
  %t57 = load ptr, ptr %t56
  call void @__ada_master_unwind(ptr %t57)
  br label %L1030
L1029:
  br label %L1033
L1033:
  %t58 = load i32, ptr %t5
  switch i32 %t58, label %L1034 [ i32 1, label %L1035 ]
L1035:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12937)
          to label %L1036 unwind label %L1032
L1036:
  br label %L1033
L1032:
  %t61 = landingpad { ptr, i32 }
          cleanup
  br label %L1031
L1030:
  store i8 1, ptr @__finalize_failed
  br label %L1033
L1034:
  %t62 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L1037, label %L1038, !prof !0
L1037:
  br label %L1028  ; a Finalize propagated an exception
L1038:
  ret i32 %t41
}


; ============================================================
; PROCEDURE Clear
  ; [turboada-runtime-legacy.ada:6029:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__clear_s2680801627(ptr nonnull noalias dereferenceable(16) %p0) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_8
  %t13 = load i64, ptr @__rt_cbnd_8
  store i64 %t13, ptr %t12
  %held_s12939 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t45 = alloca ptr
  %t55 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1040, label %L1039, !prof !1  ; stack extent probe
L1039:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1040
L1040:
  %container_s12938 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1041
L1043:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1042
L1041:
  ; [turboada-runtime-legacy.ada:6029:51]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12938)
          to label %L1045 unwind label %L1044
L1045:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_8
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12939, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12939, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1047, label %L1046, !prof !1
L1046:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1043
L1047:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12939)
          to label %L1048 unwind label %L1044
L1048:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6029:103]
  ; CALL Clear
  ; apply Clear (procedure)
  ; apply Data (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12938)
          to label %L1049 unwind label %L1044
L1049:
  invoke void @sparrow__http__limits__bucket_maps__core__table__clear_s3170214075(ptr %t40)
          to label %L1050 unwind label %L1044
L1050:
  br label %L1051
L1044:
  %t41 = landingpad { ptr, i32 }
          cleanup
  br label %L1043
L1042:
  %t42 = call i64 @__ada_current_exception()
  %t43 = load ptr, ptr @__reported_detail
  %t44 = call ptr @__ada_master_current()
  store ptr %t44, ptr %t45
  br label %L1052
L1054:
  %t46 = load ptr, ptr %t45
  call void @__ada_master_unwind(ptr %t46)
  br label %L1053
L1052:
  br label %L1056
L1056:
  %t47 = load i32, ptr %t5
  switch i32 %t47, label %L1057 [ i32 1, label %L1058 ]
L1058:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12939)
          to label %L1059 unwind label %L1055
L1059:
  br label %L1056
L1055:
  %t50 = landingpad { ptr, i32 }
          cleanup
  br label %L1054
L1053:
  store i8 1, ptr @__finalize_failed
  br label %L1056
L1057:
  %t51 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L1060, label %L1061, !prof !0
L1060:
  br label %L1062
L1062:
  %t53 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t53)  ; a Finalize propagated an exception
  unreachable
L1061:
  store ptr %t43, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t42)  ; propagates after finalization
  unreachable
L1051:
  %t54 = call ptr @__ada_master_current()
  store ptr %t54, ptr %t55
  br label %L1063
L1065:
  %t56 = load ptr, ptr %t55
  call void @__ada_master_unwind(ptr %t56)
  br label %L1064
L1063:
  br label %L1067
L1067:
  %t57 = load i32, ptr %t5
  switch i32 %t57, label %L1068 [ i32 1, label %L1069 ]
L1069:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12939)
          to label %L1070 unwind label %L1066
L1070:
  br label %L1067
L1066:
  %t60 = landingpad { ptr, i32 }
          cleanup
  br label %L1065
L1064:
  store i8 1, ptr @__finalize_failed
  br label %L1067
L1068:
  %t61 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t62 = icmp ne i8 %t61, 0
  br i1 %t62, label %L1071, label %L1072, !prof !0
L1071:
  br label %L1062  ; a Finalize propagated an exception
L1072:
  ret void
}


; ============================================================
; FUNCTION Key
  ; [turboada-runtime-legacy.ada:6030:7]
; ============================================================
define {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_s3121013725(ptr nonnull readonly dereferenceable(16) %p0) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_9
  %t13 = load i64, ptr @__rt_cbnd_9
  store i64 %t13, ptr %t12
  %held_s12941 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t67 = alloca ptr
  %t77 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1074, label %L1073, !prof !1  ; stack extent probe
L1073:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1074
L1074:
  %position_s12940 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6031:10]
  ; RETURN from Key
  ; [turboada-runtime-legacy.ada:6031:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1075
L1077:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1076
L1075:
  ; [turboada-runtime-legacy.ada:6031:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3919971034(ptr %position_s12940)
          to label %L1079 unwind label %L1078
L1079:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_9
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12941, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12941, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1081, label %L1080, !prof !1
L1080:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1077
L1081:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12941)
          to label %L1082 unwind label %L1078
L1082:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Fetch (function)
  ; apply Checked (function)
  %t41 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s4270204692(ptr %position_s12940)
          to label %L1083 unwind label %L1078
L1083:
  %t42 = icmp eq ptr %t41, null
  br i1 %t42, label %L1084, label %L1085, !prof !0
L1084:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  %t44 = inttoptr i64 %t43 to ptr
  store ptr %t44, ptr @__current_exception  ; access check (null dereference)
  %t45 = load ptr, ptr @__pending_detail
  store ptr %t45, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1077
L1085:
  %t46 = getelementptr i8, ptr %t41, i64 12  ; field
  %t47 = getelementptr i8, ptr %t46, i64 0  ; field
  %t48 = load {ptr, ptr}, ptr %t47  ; .Key
  %a.data = extractvalue {ptr, ptr} %t48, 0
  %t50 = icmp eq ptr %a.data, null
  br i1 %t50, label %L1086, label %L1087, !prof !0
L1086:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; access-to-object attribute prefix is null
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1077
L1087:
  ; apply Checked (function)
  %t55 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s4270204692(ptr %position_s12940)
          to label %L1088 unwind label %L1078
L1088:
  %t56 = icmp eq ptr %t55, null
  br i1 %t56, label %L1089, label %L1090, !prof !0
L1089:
  %t57 = ptrtoint ptr @__exc.constraint_error to i64
  %t58 = inttoptr i64 %t57 to ptr
  store ptr %t58, ptr @__current_exception  ; access check (null dereference)
  %t59 = load ptr, ptr @__pending_detail
  store ptr %t59, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1077
L1090:
  %t60 = getelementptr i8, ptr %t55, i64 12  ; field
  %t61 = getelementptr i8, ptr %t60, i64 0  ; field
  %t39 = getelementptr i8, ptr %t61, i64 0  ; 'Access
  %t62 = invoke {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__policy__fetch_s2449464558(ptr %t39)
          to label %L1091 unwind label %L1078
L1091:
  br label %L1092
L1078:
  %t63 = landingpad { ptr, i32 }
          cleanup
  br label %L1077
L1076:
  %t64 = call i64 @__ada_current_exception()
  %t65 = load ptr, ptr @__reported_detail
  %t66 = call ptr @__ada_master_current()
  store ptr %t66, ptr %t67
  br label %L1093
L1095:
  %t68 = load ptr, ptr %t67
  call void @__ada_master_unwind(ptr %t68)
  br label %L1094
L1093:
  br label %L1097
L1097:
  %t69 = load i32, ptr %t5
  switch i32 %t69, label %L1098 [ i32 1, label %L1099 ]
L1099:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12941)
          to label %L1100 unwind label %L1096
L1100:
  br label %L1097
L1096:
  %t72 = landingpad { ptr, i32 }
          cleanup
  br label %L1095
L1094:
  store i8 1, ptr @__finalize_failed
  br label %L1097
L1098:
  %t73 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L1101, label %L1102, !prof !0
L1101:
  br label %L1103
L1103:
  %t75 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t75)  ; a Finalize propagated an exception
  unreachable
L1102:
  store ptr %t65, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t64)  ; propagates after finalization
  unreachable
L1092:
  %t76 = call ptr @__ada_master_current()
  store ptr %t76, ptr %t77
  br label %L1104
L1106:
  %t78 = load ptr, ptr %t77
  call void @__ada_master_unwind(ptr %t78)
  br label %L1105
L1104:
  br label %L1108
L1108:
  %t79 = load i32, ptr %t5
  switch i32 %t79, label %L1109 [ i32 1, label %L1110 ]
L1110:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12941)
          to label %L1111 unwind label %L1107
L1111:
  br label %L1108
L1107:
  %t82 = landingpad { ptr, i32 }
          cleanup
  br label %L1106
L1105:
  store i8 1, ptr @__finalize_failed
  br label %L1108
L1109:
  %t83 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t84 = icmp ne i8 %t83, 0
  br i1 %t84, label %L1112, label %L1113, !prof !0
L1112:
  br label %L1103  ; a Finalize propagated an exception
L1113:
  %a.data.85 = extractvalue {ptr, ptr} %t62, 0
  %a.bounds = extractvalue {ptr, ptr} %t62, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t91 = sext i32 %a1.first to i64
  %t92 = sext i32 %a1.last to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t97 = mul i64 %t96, 1
  %a.block.bytes = add i64 %t97, 8  ; bounds and elements together
  %a.bounds.99 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.100 = getelementptr i8, ptr %a.bounds.99, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.99, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.100, ptr %a.data.85, i64 %t97, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.100, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.99, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Key
  ; [turboada-runtime-legacy.ada:6032:7]
; ============================================================
define {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_s2400963693(ptr nonnull readonly dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_10
  %t13 = load i64, ptr @__rt_cbnd_10
  store i64 %t13, ptr %t12
  %held_s12944 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t69 = alloca ptr
  %t79 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1115, label %L1114, !prof !1  ; stack extent probe
L1114:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1115
L1115:
  %container_s12942 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s12943 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6033:10]
  ; RETURN from Key
  ; [turboada-runtime-legacy.ada:6033:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1116
L1118:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1117
L1116:
  ; [turboada-runtime-legacy.ada:6033:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12942)
          to label %L1120 unwind label %L1119
L1120:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_10
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12944, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12944, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1122, label %L1121, !prof !1
L1121:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1118
L1122:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12944)
          to label %L1123 unwind label %L1119
L1123:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Fetch (function)
  ; apply Checked (function)
  %t42 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s2447459780(ptr %container_s12942, ptr %position_s12943)
          to label %L1124 unwind label %L1119
L1124:
  %t43 = icmp eq ptr %t42, null
  br i1 %t43, label %L1125, label %L1126, !prof !0
L1125:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  %t45 = inttoptr i64 %t44 to ptr
  store ptr %t45, ptr @__current_exception  ; access check (null dereference)
  %t46 = load ptr, ptr @__pending_detail
  store ptr %t46, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1118
L1126:
  %t47 = getelementptr i8, ptr %t42, i64 12  ; field
  %t48 = getelementptr i8, ptr %t47, i64 0  ; field
  %t49 = load {ptr, ptr}, ptr %t48  ; .Key
  %a.data = extractvalue {ptr, ptr} %t49, 0
  %t51 = icmp eq ptr %a.data, null
  br i1 %t51, label %L1127, label %L1128, !prof !0
L1127:
  %t52 = ptrtoint ptr @__exc.constraint_error to i64
  %t53 = inttoptr i64 %t52 to ptr
  store ptr %t53, ptr @__current_exception  ; access-to-object attribute prefix is null
  %t54 = load ptr, ptr @__pending_detail
  store ptr %t54, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1118
L1128:
  ; apply Checked (function)
  %t57 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s2447459780(ptr %container_s12942, ptr %position_s12943)
          to label %L1129 unwind label %L1119
L1129:
  %t58 = icmp eq ptr %t57, null
  br i1 %t58, label %L1130, label %L1131, !prof !0
L1130:
  %t59 = ptrtoint ptr @__exc.constraint_error to i64
  %t60 = inttoptr i64 %t59 to ptr
  store ptr %t60, ptr @__current_exception  ; access check (null dereference)
  %t61 = load ptr, ptr @__pending_detail
  store ptr %t61, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1118
L1131:
  %t62 = getelementptr i8, ptr %t57, i64 12  ; field
  %t63 = getelementptr i8, ptr %t62, i64 0  ; field
  %t39 = getelementptr i8, ptr %t63, i64 0  ; 'Access
  %t64 = invoke {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__policy__fetch_s2449464558(ptr %t39)
          to label %L1132 unwind label %L1119
L1132:
  br label %L1133
L1119:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L1118
L1117:
  %t66 = call i64 @__ada_current_exception()
  %t67 = load ptr, ptr @__reported_detail
  %t68 = call ptr @__ada_master_current()
  store ptr %t68, ptr %t69
  br label %L1134
L1136:
  %t70 = load ptr, ptr %t69
  call void @__ada_master_unwind(ptr %t70)
  br label %L1135
L1134:
  br label %L1138
L1138:
  %t71 = load i32, ptr %t5
  switch i32 %t71, label %L1139 [ i32 1, label %L1140 ]
L1140:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12944)
          to label %L1141 unwind label %L1137
L1141:
  br label %L1138
L1137:
  %t74 = landingpad { ptr, i32 }
          cleanup
  br label %L1136
L1135:
  store i8 1, ptr @__finalize_failed
  br label %L1138
L1139:
  %t75 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L1142, label %L1143, !prof !0
L1142:
  br label %L1144
L1144:
  %t77 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t77)  ; a Finalize propagated an exception
  unreachable
L1143:
  store ptr %t67, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t66)  ; propagates after finalization
  unreachable
L1133:
  %t78 = call ptr @__ada_master_current()
  store ptr %t78, ptr %t79
  br label %L1145
L1147:
  %t80 = load ptr, ptr %t79
  call void @__ada_master_unwind(ptr %t80)
  br label %L1146
L1145:
  br label %L1149
L1149:
  %t81 = load i32, ptr %t5
  switch i32 %t81, label %L1150 [ i32 1, label %L1151 ]
L1151:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12944)
          to label %L1152 unwind label %L1148
L1152:
  br label %L1149
L1148:
  %t84 = landingpad { ptr, i32 }
          cleanup
  br label %L1147
L1146:
  store i8 1, ptr @__finalize_failed
  br label %L1149
L1150:
  %t85 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L1153, label %L1154, !prof !0
L1153:
  br label %L1144  ; a Finalize propagated an exception
L1154:
  %a.data.87 = extractvalue {ptr, ptr} %t64, 0
  %a.bounds = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t93 = sext i32 %a1.first to i64
  %t94 = sext i32 %a1.last to i64
  %t95 = sub i64 %t94, %t93
  %t96 = add i64 %t95, 1
  %t97 = icmp sgt i64 %t93, %t94
  %t98 = select i1 %t97, i64 0, i64 %t96
  %t99 = mul i64 %t98, 1
  %a.block.bytes = add i64 %t99, 8  ; bounds and elements together
  %a.bounds.101 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.102 = getelementptr i8, ptr %a.bounds.101, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.101, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.102, ptr %a.data.87, i64 %t99, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.102, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.101, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Element
  ; [turboada-runtime-legacy.ada:6034:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__core__element_s3093867488(ptr nonnull readonly dereferenceable(16) %p0) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_11
  %t13 = load i64, ptr @__rt_cbnd_11
  store i64 %t13, ptr %t12
  %held_s12946 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t62 = alloca i128, align 8  ; the result came back as a value
  %t67 = alloca ptr
  %t77 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1156, label %L1155, !prof !1  ; stack extent probe
L1155:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1156
L1156:
  %position_s12945 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6035:10]
  ; RETURN from Element
  ; [turboada-runtime-legacy.ada:6035:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1157
L1159:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1158
L1157:
  ; [turboada-runtime-legacy.ada:6035:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3919971034(ptr %position_s12945)
          to label %L1161 unwind label %L1160
L1161:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_11
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12946, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12946, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1163, label %L1162, !prof !1
L1162:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1159
L1163:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12946)
          to label %L1164 unwind label %L1160
L1164:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Fetch (function)
  ; apply Checked (function)
  %t41 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s4270204692(ptr %position_s12945)
          to label %L1165 unwind label %L1160
L1165:
  %t42 = icmp eq ptr %t41, null
  br i1 %t42, label %L1166, label %L1167, !prof !0
L1166:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  %t44 = inttoptr i64 %t43 to ptr
  store ptr %t44, ptr @__current_exception  ; access check (null dereference)
  %t45 = load ptr, ptr @__pending_detail
  store ptr %t45, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1159
L1167:
  %t46 = getelementptr i8, ptr %t41, i64 12  ; field
  %t47 = getelementptr i8, ptr %t46, i64 16  ; field
  %t48 = load ptr, ptr %t47  ; .Element
  %t49 = icmp eq ptr %t48, null
  br i1 %t49, label %L1168, label %L1169, !prof !0
L1168:
  %t50 = ptrtoint ptr @__exc.constraint_error to i64
  %t51 = inttoptr i64 %t50 to ptr
  store ptr %t51, ptr @__current_exception  ; access-to-object attribute prefix is null
  %t52 = load ptr, ptr @__pending_detail
  store ptr %t52, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1159
L1169:
  ; apply Checked (function)
  %t54 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s4270204692(ptr %position_s12945)
          to label %L1170 unwind label %L1160
L1170:
  %t55 = icmp eq ptr %t54, null
  br i1 %t55, label %L1171, label %L1172, !prof !0
L1171:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  %t57 = inttoptr i64 %t56 to ptr
  store ptr %t57, ptr @__current_exception  ; access check (null dereference)
  %t58 = load ptr, ptr @__pending_detail
  store ptr %t58, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1159
L1172:
  %t59 = getelementptr i8, ptr %t54, i64 12  ; field
  %t60 = getelementptr i8, ptr %t59, i64 16  ; field
  %t39 = getelementptr i8, ptr %t60, i64 0  ; 'Access
  %t61 = invoke i128 @sparrow__http__limits__bucket_maps__elements__policy__fetch_s2856180362(ptr %t39)
          to label %L1173 unwind label %L1160
L1173:
  store i128 %t61, ptr %t62, align 8
  br label %L1174
L1160:
  %t63 = landingpad { ptr, i32 }
          cleanup
  br label %L1159
L1158:
  %t64 = call i64 @__ada_current_exception()
  %t65 = load ptr, ptr @__reported_detail
  %t66 = call ptr @__ada_master_current()
  store ptr %t66, ptr %t67
  br label %L1175
L1177:
  %t68 = load ptr, ptr %t67
  call void @__ada_master_unwind(ptr %t68)
  br label %L1176
L1175:
  br label %L1179
L1179:
  %t69 = load i32, ptr %t5
  switch i32 %t69, label %L1180 [ i32 1, label %L1181 ]
L1181:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12946)
          to label %L1182 unwind label %L1178
L1182:
  br label %L1179
L1178:
  %t72 = landingpad { ptr, i32 }
          cleanup
  br label %L1177
L1176:
  store i8 1, ptr @__finalize_failed
  br label %L1179
L1180:
  %t73 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L1183, label %L1184, !prof !0
L1183:
  br label %L1185
L1185:
  %t75 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t75)  ; a Finalize propagated an exception
  unreachable
L1184:
  store ptr %t65, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t64)  ; propagates after finalization
  unreachable
L1174:
  %t76 = call ptr @__ada_master_current()
  store ptr %t76, ptr %t77
  br label %L1186
L1188:
  %t78 = load ptr, ptr %t77
  call void @__ada_master_unwind(ptr %t78)
  br label %L1187
L1186:
  br label %L1190
L1190:
  %t79 = load i32, ptr %t5
  switch i32 %t79, label %L1191 [ i32 1, label %L1192 ]
L1192:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12946)
          to label %L1193 unwind label %L1189
L1193:
  br label %L1190
L1189:
  %t82 = landingpad { ptr, i32 }
          cleanup
  br label %L1188
L1187:
  store i8 1, ptr @__finalize_failed
  br label %L1190
L1191:
  %t83 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t84 = icmp ne i8 %t83, 0
  br i1 %t84, label %L1194, label %L1195, !prof !0
L1194:
  br label %L1185  ; a Finalize propagated an exception
L1195:
  %t85 = load i128, ptr %t62, align 1  ; the result travels in registers
  ret i128 %t85
}


; ============================================================
; FUNCTION Element
  ; [turboada-runtime-legacy.ada:6036:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__core__element_s2485532176(ptr nonnull readonly dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_12
  %t13 = load i64, ptr @__rt_cbnd_12
  store i64 %t13, ptr %t12
  %held_s12949 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t64 = alloca i128, align 8  ; the result came back as a value
  %t69 = alloca ptr
  %t79 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1197, label %L1196, !prof !1  ; stack extent probe
L1196:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1197
L1197:
  %container_s12947 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s12948 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6037:10]
  ; RETURN from Element
  ; [turboada-runtime-legacy.ada:6037:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1198
L1200:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1199
L1198:
  ; [turboada-runtime-legacy.ada:6037:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12947)
          to label %L1202 unwind label %L1201
L1202:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_12
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12949, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12949, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1204, label %L1203, !prof !1
L1203:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1200
L1204:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12949)
          to label %L1205 unwind label %L1201
L1205:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Fetch (function)
  ; apply Checked (function)
  %t42 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s2447459780(ptr %container_s12947, ptr %position_s12948)
          to label %L1206 unwind label %L1201
L1206:
  %t43 = icmp eq ptr %t42, null
  br i1 %t43, label %L1207, label %L1208, !prof !0
L1207:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  %t45 = inttoptr i64 %t44 to ptr
  store ptr %t45, ptr @__current_exception  ; access check (null dereference)
  %t46 = load ptr, ptr @__pending_detail
  store ptr %t46, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1200
L1208:
  %t47 = getelementptr i8, ptr %t42, i64 12  ; field
  %t48 = getelementptr i8, ptr %t47, i64 16  ; field
  %t49 = load ptr, ptr %t48  ; .Element
  %t50 = icmp eq ptr %t49, null
  br i1 %t50, label %L1209, label %L1210, !prof !0
L1209:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; access-to-object attribute prefix is null
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1200
L1210:
  ; apply Checked (function)
  %t56 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s2447459780(ptr %container_s12947, ptr %position_s12948)
          to label %L1211 unwind label %L1201
L1211:
  %t57 = icmp eq ptr %t56, null
  br i1 %t57, label %L1212, label %L1213, !prof !0
L1212:
  %t58 = ptrtoint ptr @__exc.constraint_error to i64
  %t59 = inttoptr i64 %t58 to ptr
  store ptr %t59, ptr @__current_exception  ; access check (null dereference)
  %t60 = load ptr, ptr @__pending_detail
  store ptr %t60, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1200
L1213:
  %t61 = getelementptr i8, ptr %t56, i64 12  ; field
  %t62 = getelementptr i8, ptr %t61, i64 16  ; field
  %t39 = getelementptr i8, ptr %t62, i64 0  ; 'Access
  %t63 = invoke i128 @sparrow__http__limits__bucket_maps__elements__policy__fetch_s2856180362(ptr %t39)
          to label %L1214 unwind label %L1201
L1214:
  store i128 %t63, ptr %t64, align 8
  br label %L1215
L1201:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L1200
L1199:
  %t66 = call i64 @__ada_current_exception()
  %t67 = load ptr, ptr @__reported_detail
  %t68 = call ptr @__ada_master_current()
  store ptr %t68, ptr %t69
  br label %L1216
L1218:
  %t70 = load ptr, ptr %t69
  call void @__ada_master_unwind(ptr %t70)
  br label %L1217
L1216:
  br label %L1220
L1220:
  %t71 = load i32, ptr %t5
  switch i32 %t71, label %L1221 [ i32 1, label %L1222 ]
L1222:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12949)
          to label %L1223 unwind label %L1219
L1223:
  br label %L1220
L1219:
  %t74 = landingpad { ptr, i32 }
          cleanup
  br label %L1218
L1217:
  store i8 1, ptr @__finalize_failed
  br label %L1220
L1221:
  %t75 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L1224, label %L1225, !prof !0
L1224:
  br label %L1226
L1226:
  %t77 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t77)  ; a Finalize propagated an exception
  unreachable
L1225:
  store ptr %t67, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t66)  ; propagates after finalization
  unreachable
L1215:
  %t78 = call ptr @__ada_master_current()
  store ptr %t78, ptr %t79
  br label %L1227
L1229:
  %t80 = load ptr, ptr %t79
  call void @__ada_master_unwind(ptr %t80)
  br label %L1228
L1227:
  br label %L1231
L1231:
  %t81 = load i32, ptr %t5
  switch i32 %t81, label %L1232 [ i32 1, label %L1233 ]
L1233:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12949)
          to label %L1234 unwind label %L1230
L1234:
  br label %L1231
L1230:
  %t84 = landingpad { ptr, i32 }
          cleanup
  br label %L1229
L1228:
  store i8 1, ptr @__finalize_failed
  br label %L1231
L1232:
  %t85 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L1235, label %L1236, !prof !0
L1235:
  br label %L1226  ; a Finalize propagated an exception
L1236:
  %t87 = load i128, ptr %t64, align 1  ; the result travels in registers
  ret i128 %t87
}


; ============================================================
; PROCEDURE Replace_Element
  ; [turboada-runtime-legacy.ada:6038:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__replace_element_s2703939120(ptr nonnull noalias dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1, ptr nonnull readonly dereferenceable(16) %p2) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_13
  %t13 = load i64, ptr @__rt_cbnd_13
  store i64 %t13, ptr %t12
  %held_s12953 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %node_s12954 = alloca ptr, align 8
  %t51 = alloca ptr
  %t61 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1238, label %L1237, !prof !1  ; stack extent probe
L1237:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1238
L1238:
  %container_s12950 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s12951 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %new_item_s12952 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1239
L1241:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1240
L1239:
  ; [turboada-runtime-legacy.ada:6039:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12950)
          to label %L1243 unwind label %L1242
L1243:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_13
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12953, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12953, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1245, label %L1244, !prof !1
L1244:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1241
L1245:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12953)
          to label %L1246 unwind label %L1242
L1246:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6040:9]
  ; CONST Node : ptr
  ; apply Checked (function)
  %t41 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s2447459780(ptr %container_s12950, ptr %position_s12951)
          to label %L1247 unwind label %L1242
L1247:
  store ptr %t41, ptr %node_s12954
  ; [turboada-runtime-legacy.ada:6042:11]
  ; CALL Check_Elements
  ; apply Check_Elements (procedure)
  ; apply Counts (function)
  ; apply Data (function)
  %t43 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12950)
          to label %L1248 unwind label %L1242
L1248:
  %t44 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t43)
          to label %L1249 unwind label %L1242
L1249:
  invoke void @ada__containers__balanced_trees__check_elements_s4070302389(ptr %t44)
          to label %L1250 unwind label %L1242
L1250:
  ; [turboada-runtime-legacy.ada:6043:11]
  ; CALL Put
  ; apply Put (procedure)
  %t45 = load ptr, ptr %node_s12954
  invoke void @sparrow__http__limits__bucket_maps__core__put_s3191461523(ptr %t45, ptr %new_item_s12952)
          to label %L1251 unwind label %L1242
L1251:
  br label %L1252
L1242:
  %t47 = landingpad { ptr, i32 }
          cleanup
  br label %L1241
L1240:
  %t48 = call i64 @__ada_current_exception()
  %t49 = load ptr, ptr @__reported_detail
  %t50 = call ptr @__ada_master_current()
  store ptr %t50, ptr %t51
  br label %L1253
L1255:
  %t52 = load ptr, ptr %t51
  call void @__ada_master_unwind(ptr %t52)
  br label %L1254
L1253:
  br label %L1257
L1257:
  %t53 = load i32, ptr %t5
  switch i32 %t53, label %L1258 [ i32 1, label %L1259 ]
L1259:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12953)
          to label %L1260 unwind label %L1256
L1260:
  br label %L1257
L1256:
  %t56 = landingpad { ptr, i32 }
          cleanup
  br label %L1255
L1254:
  store i8 1, ptr @__finalize_failed
  br label %L1257
L1258:
  %t57 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L1261, label %L1262, !prof !0
L1261:
  br label %L1263
L1263:
  %t59 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t59)  ; a Finalize propagated an exception
  unreachable
L1262:
  store ptr %t49, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t48)  ; propagates after finalization
  unreachable
L1252:
  %t60 = call ptr @__ada_master_current()
  store ptr %t60, ptr %t61
  br label %L1264
L1266:
  %t62 = load ptr, ptr %t61
  call void @__ada_master_unwind(ptr %t62)
  br label %L1265
L1264:
  br label %L1268
L1268:
  %t63 = load i32, ptr %t5
  switch i32 %t63, label %L1269 [ i32 1, label %L1270 ]
L1270:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12953)
          to label %L1271 unwind label %L1267
L1271:
  br label %L1268
L1267:
  %t66 = landingpad { ptr, i32 }
          cleanup
  br label %L1266
L1265:
  store i8 1, ptr @__finalize_failed
  br label %L1268
L1269:
  %t67 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L1272, label %L1273, !prof !0
L1272:
  br label %L1263  ; a Finalize propagated an exception
L1273:
  ret void
}


; ============================================================
; PROCEDURE Query_Element
  ; [turboada-runtime-legacy.ada:6045:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__query_element_s2931163104(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [16 x i8], align 16  ; the state of the types this activation elaborates
  %process_s12956 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_14
  %t13 = load i64, ptr @__rt_cbnd_14
  store i64 %t13, ptr %t12
  %held_s12957 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %node_s12958 = alloca ptr, align 8
  %t46 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_15
  %t47 = load i64, ptr @__rt_cbnd_15
  store i64 %t47, ptr %t46
  %busy_s12959 = alloca [9 x i8], align 8  ; record type
  %t66 = alloca ptr
  %t69 = alloca i8
  %t99 = alloca ptr
  %t111 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1275, label %L1274, !prof !1  ; stack extent probe
L1274:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1275
L1275:
  %position_s12955 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %process_s12956
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1276
L1278:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1277
L1276:
  ; [turboada-runtime-legacy.ada:6046:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3919971034(ptr %position_s12955)
          to label %L1280 unwind label %L1279
L1280:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_14
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12957, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12957, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 2 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1282, label %L1281, !prof !1
L1281:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1278
L1282:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 2, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12957)
          to label %L1283 unwind label %L1279
L1283:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6047:9]
  ; CONST Node : ptr
  ; apply Checked (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s4270204692(ptr %position_s12955)
          to label %L1284 unwind label %L1279
L1284:
  store ptr %t40, ptr %node_s12958
  ; [turboada-runtime-legacy.ada:6048:9]
  ; VAR Busy : ptr
  ; apply Counts (function)
  %t42 = getelementptr i8, ptr %position_s12955, i64 0  ; field
  %t43 = load ptr, ptr %t42  ; .Data
  %t44 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t43)
          to label %L1285 unwind label %L1279
L1285:
  %t45 = ptrtoint ptr %t44 to i64
  store i64 %t45, ptr @__rt_cbnd_15
  store i64 %t45, ptr %t46
  %t48 = getelementptr i8, ptr %busy_s12959, i64 0
  call void @llvm.memset.p0.i64(ptr %t48, i8 0, i64 9, i1 false)  ; cleared
  %t49 = getelementptr i8, ptr %busy_s12959, i64 0
  %t50 = load i64, ptr %t46
  %t51 = inttoptr i64 %t50 to ptr
  %t52 = getelementptr i8, ptr %t49, i64 0  ; field
  store ptr %t51, ptr %t52  ; .Counts
  %t56 = sext i8 1 to i32
  %t57 = icmp sge i32 %t56, 0
  %t58 = icmp sle i32 %t56, 1
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L1287, label %L1286, !prof !1
L1286:
  %t60 = ptrtoint ptr @__exc.constraint_error to i64
  %t61 = inttoptr i64 %t60 to ptr
  store ptr %t61, ptr @__current_exception  ; bound check
  %t62 = load ptr, ptr @__pending_detail
  store ptr %t62, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1278
L1287:
  %t63 = getelementptr i8, ptr %t49, i64 8  ; field
  store i8 1, ptr %t63  ; .Locking
  %t64 = getelementptr i8, ptr %t49, i64 0  ; field
  %t65 = load ptr, ptr %t64  ; .Counts
  store ptr %t65, ptr %t66
  %t67 = getelementptr i8, ptr %t49, i64 8  ; field
  %t68 = load i8, ptr %t67  ; .Locking
  store i8 %t68, ptr %t69
  %t70 = getelementptr i8, ptr %t49, i64 0  ; Counts disc bind
  %t71 = getelementptr i8, ptr %t49, i64 8  ; Locking disc bind
  invoke void @ada__containers__balanced_trees__hold.initialize(ptr %busy_s12959)
          to label %L1288 unwind label %L1279
L1288:
  store i32 2, ptr %t5
  ; [turboada-runtime-legacy.ada:6050:11]
  ; apply Process (symbol)
  %t73 = load {ptr, ptr}, ptr %process_s12956
  %a.data = extractvalue {ptr, ptr} %t73, 0
  %a.bounds = extractvalue {ptr, ptr} %t73, 1
  %t76 = icmp eq ptr %a.data, null
  br i1 %t76, label %L1289, label %L1290, !prof !0
L1289:
  %t77 = ptrtoint ptr @__exc.constraint_error to i64
  %t78 = inttoptr i64 %t77 to ptr
  store ptr %t78, ptr @__current_exception  ; access check (null dereference)
  %t79 = load ptr, ptr @__pending_detail
  store ptr %t79, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1278
L1290:
  ; apply Key_Of (function)
  %t80 = load ptr, ptr %node_s12958
  %t81 = invoke {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_of_s2218471898(ptr %t80)
          to label %L1291 unwind label %L1279
L1291:
  %a.data.83 = extractvalue {ptr, ptr} %t81, 0
  %t84 = icmp eq ptr %a.data.83, null
  br i1 %t84, label %L1292, label %L1293, !prof !0
L1292:
  %t85 = ptrtoint ptr @__exc.constraint_error to i64
  %t86 = inttoptr i64 %t85 to ptr
  store ptr %t86, ptr @__current_exception  ; access check (null dereference)
  %t87 = load ptr, ptr @__pending_detail
  store ptr %t87, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1278
L1293:
  ; apply Element_Of (function)
  %t88 = load ptr, ptr %node_s12958
  %t89 = invoke ptr @sparrow__http__limits__bucket_maps__core__element_of_s2579531981(ptr %t88)
          to label %L1294 unwind label %L1279
L1294:
  %t91 = icmp eq ptr %t89, null
  br i1 %t91, label %L1295, label %L1296, !prof !0
L1295:
  %t92 = ptrtoint ptr @__exc.constraint_error to i64
  %t93 = inttoptr i64 %t92 to ptr
  store ptr %t93, ptr @__current_exception  ; access check (null dereference)
  %t94 = load ptr, ptr @__pending_detail
  store ptr %t94, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1278
L1296:
  invoke void %a.data(ptr %a.bounds, {ptr, ptr} %t81, ptr %t89)
          to label %L1297 unwind label %L1279
L1297:
  br label %L1298
L1279:
  %t95 = landingpad { ptr, i32 }
          cleanup
  br label %L1278
L1277:
  %t96 = call i64 @__ada_current_exception()
  %t97 = load ptr, ptr @__reported_detail
  %t98 = call ptr @__ada_master_current()
  store ptr %t98, ptr %t99
  br label %L1299
L1301:
  %t100 = load ptr, ptr %t99
  call void @__ada_master_unwind(ptr %t100)
  br label %L1300
L1299:
  br label %L1303
L1303:
  %t101 = load i32, ptr %t5
  switch i32 %t101, label %L1304 [ i32 1, label %L1305 i32 2, label %L1306 ]
L1306:
  store i32 1, ptr %t5
  invoke void @ada__containers__balanced_trees__hold.finalize(ptr %busy_s12959)
          to label %L1307 unwind label %L1302
L1307:
  br label %L1303
L1305:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12957)
          to label %L1308 unwind label %L1302
L1308:
  br label %L1303
L1302:
  %t106 = landingpad { ptr, i32 }
          cleanup
  br label %L1301
L1300:
  store i8 1, ptr @__finalize_failed
  br label %L1303
L1304:
  %t107 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L1309, label %L1310, !prof !0
L1309:
  br label %L1311
L1311:
  %t109 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t109)  ; a Finalize propagated an exception
  unreachable
L1310:
  store ptr %t97, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t96)  ; propagates after finalization
  unreachable
L1298:
  %t110 = call ptr @__ada_master_current()
  store ptr %t110, ptr %t111
  br label %L1312
L1314:
  %t112 = load ptr, ptr %t111
  call void @__ada_master_unwind(ptr %t112)
  br label %L1313
L1312:
  br label %L1316
L1316:
  %t113 = load i32, ptr %t5
  switch i32 %t113, label %L1317 [ i32 1, label %L1318 i32 2, label %L1319 ]
L1319:
  store i32 1, ptr %t5
  invoke void @ada__containers__balanced_trees__hold.finalize(ptr %busy_s12959)
          to label %L1320 unwind label %L1315
L1320:
  br label %L1316
L1318:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12957)
          to label %L1321 unwind label %L1315
L1321:
  br label %L1316
L1315:
  %t118 = landingpad { ptr, i32 }
          cleanup
  br label %L1314
L1313:
  store i8 1, ptr @__finalize_failed
  br label %L1316
L1317:
  %t119 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t120 = icmp ne i8 %t119, 0
  br i1 %t120, label %L1322, label %L1323, !prof !0
L1322:
  br label %L1311  ; a Finalize propagated an exception
L1323:
  ret void
}


; ============================================================
; PROCEDURE Update_Element
  ; [turboada-runtime-legacy.ada:6052:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__update_element_s3321344710(ptr nonnull noalias dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1, {ptr, ptr} %p2) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [16 x i8], align 16  ; the state of the types this activation elaborates
  %process_s12962 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_16
  %t13 = load i64, ptr @__rt_cbnd_16
  store i64 %t13, ptr %t12
  %held_s12963 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %node_s12964 = alloca ptr, align 8
  %t47 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_17
  %t48 = load i64, ptr @__rt_cbnd_17
  store i64 %t48, ptr %t47
  %busy_s12965 = alloca [9 x i8], align 8  ; record type
  %t67 = alloca ptr
  %t70 = alloca i8
  %t99 = alloca ptr
  %t111 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1325, label %L1324, !prof !1  ; stack extent probe
L1324:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1325
L1325:
  %container_s12960 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s12961 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %process_s12962
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1326
L1328:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1327
L1326:
  ; [turboada-runtime-legacy.ada:6053:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12960)
          to label %L1330 unwind label %L1329
L1330:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_16
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12963, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12963, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1332, label %L1331, !prof !1
L1331:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1328
L1332:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12963)
          to label %L1333 unwind label %L1329
L1333:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6054:9]
  ; CONST Node : ptr
  ; apply Checked (function)
  %t41 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s2447459780(ptr %container_s12960, ptr %position_s12961)
          to label %L1334 unwind label %L1329
L1334:
  store ptr %t41, ptr %node_s12964
  ; [turboada-runtime-legacy.ada:6055:9]
  ; VAR Busy : ptr
  ; apply Counts (function)
  %t43 = getelementptr i8, ptr %position_s12961, i64 0  ; field
  %t44 = load ptr, ptr %t43  ; .Data
  %t45 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t44)
          to label %L1335 unwind label %L1329
L1335:
  %t46 = ptrtoint ptr %t45 to i64
  store i64 %t46, ptr @__rt_cbnd_17
  store i64 %t46, ptr %t47
  %t49 = getelementptr i8, ptr %busy_s12965, i64 0
  call void @llvm.memset.p0.i64(ptr %t49, i8 0, i64 9, i1 false)  ; cleared
  %t50 = getelementptr i8, ptr %busy_s12965, i64 0
  %t51 = load i64, ptr %t47
  %t52 = inttoptr i64 %t51 to ptr
  %t53 = getelementptr i8, ptr %t50, i64 0  ; field
  store ptr %t52, ptr %t53  ; .Counts
  %t57 = sext i8 1 to i32
  %t58 = icmp sge i32 %t57, 0
  %t59 = icmp sle i32 %t57, 1
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L1337, label %L1336, !prof !1
L1336:
  %t61 = ptrtoint ptr @__exc.constraint_error to i64
  %t62 = inttoptr i64 %t61 to ptr
  store ptr %t62, ptr @__current_exception  ; bound check
  %t63 = load ptr, ptr @__pending_detail
  store ptr %t63, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1328
L1337:
  %t64 = getelementptr i8, ptr %t50, i64 8  ; field
  store i8 1, ptr %t64  ; .Locking
  %t65 = getelementptr i8, ptr %t50, i64 0  ; field
  %t66 = load ptr, ptr %t65  ; .Counts
  store ptr %t66, ptr %t67
  %t68 = getelementptr i8, ptr %t50, i64 8  ; field
  %t69 = load i8, ptr %t68  ; .Locking
  store i8 %t69, ptr %t70
  %t71 = getelementptr i8, ptr %t50, i64 0  ; Counts disc bind
  %t72 = getelementptr i8, ptr %t50, i64 8  ; Locking disc bind
  invoke void @ada__containers__balanced_trees__hold.initialize(ptr %busy_s12965)
          to label %L1338 unwind label %L1329
L1338:
  store i32 2, ptr %t5
  ; [turboada-runtime-legacy.ada:6057:11]
  ; apply Process (symbol)
  %t74 = load {ptr, ptr}, ptr %process_s12962
  %a.data = extractvalue {ptr, ptr} %t74, 0
  %a.bounds = extractvalue {ptr, ptr} %t74, 1
  %t77 = icmp eq ptr %a.data, null
  br i1 %t77, label %L1339, label %L1340, !prof !0
L1339:
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  %t79 = inttoptr i64 %t78 to ptr
  store ptr %t79, ptr @__current_exception  ; access check (null dereference)
  %t80 = load ptr, ptr @__pending_detail
  store ptr %t80, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1328
L1340:
  ; apply Key_Of (function)
  %t81 = load ptr, ptr %node_s12964
  %t82 = invoke {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_of_s2218471898(ptr %t81)
          to label %L1341 unwind label %L1329
L1341:
  %a.data.84 = extractvalue {ptr, ptr} %t82, 0
  %t85 = icmp eq ptr %a.data.84, null
  br i1 %t85, label %L1342, label %L1343, !prof !0
L1342:
  %t86 = ptrtoint ptr @__exc.constraint_error to i64
  %t87 = inttoptr i64 %t86 to ptr
  store ptr %t87, ptr @__current_exception  ; access check (null dereference)
  %t88 = load ptr, ptr @__pending_detail
  store ptr %t88, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1328
L1343:
  ; apply Element_Of (function)
  %t89 = load ptr, ptr %node_s12964
  %t90 = invoke ptr @sparrow__http__limits__bucket_maps__core__element_of_s2579531981(ptr %t89)
          to label %L1344 unwind label %L1329
L1344:
  %t91 = icmp eq ptr %t90, null
  br i1 %t91, label %L1345, label %L1346, !prof !0
L1345:
  %t92 = ptrtoint ptr @__exc.constraint_error to i64
  %t93 = inttoptr i64 %t92 to ptr
  store ptr %t93, ptr @__current_exception  ; access check (null dereference)
  %t94 = load ptr, ptr @__pending_detail
  store ptr %t94, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1328
L1346:
  invoke void %a.data(ptr %a.bounds, {ptr, ptr} %t82, ptr %t90)
          to label %L1347 unwind label %L1329
L1347:
  br label %L1348
L1329:
  %t95 = landingpad { ptr, i32 }
          cleanup
  br label %L1328
L1327:
  %t96 = call i64 @__ada_current_exception()
  %t97 = load ptr, ptr @__reported_detail
  %t98 = call ptr @__ada_master_current()
  store ptr %t98, ptr %t99
  br label %L1349
L1351:
  %t100 = load ptr, ptr %t99
  call void @__ada_master_unwind(ptr %t100)
  br label %L1350
L1349:
  br label %L1353
L1353:
  %t101 = load i32, ptr %t5
  switch i32 %t101, label %L1354 [ i32 1, label %L1355 i32 2, label %L1356 ]
L1356:
  store i32 1, ptr %t5
  invoke void @ada__containers__balanced_trees__hold.finalize(ptr %busy_s12965)
          to label %L1357 unwind label %L1352
L1357:
  br label %L1353
L1355:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12963)
          to label %L1358 unwind label %L1352
L1358:
  br label %L1353
L1352:
  %t106 = landingpad { ptr, i32 }
          cleanup
  br label %L1351
L1350:
  store i8 1, ptr @__finalize_failed
  br label %L1353
L1354:
  %t107 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L1359, label %L1360, !prof !0
L1359:
  br label %L1361
L1361:
  %t109 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t109)  ; a Finalize propagated an exception
  unreachable
L1360:
  store ptr %t97, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t96)  ; propagates after finalization
  unreachable
L1348:
  %t110 = call ptr @__ada_master_current()
  store ptr %t110, ptr %t111
  br label %L1362
L1364:
  %t112 = load ptr, ptr %t111
  call void @__ada_master_unwind(ptr %t112)
  br label %L1363
L1362:
  br label %L1366
L1366:
  %t113 = load i32, ptr %t5
  switch i32 %t113, label %L1367 [ i32 1, label %L1368 i32 2, label %L1369 ]
L1369:
  store i32 1, ptr %t5
  invoke void @ada__containers__balanced_trees__hold.finalize(ptr %busy_s12965)
          to label %L1370 unwind label %L1365
L1370:
  br label %L1366
L1368:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12963)
          to label %L1371 unwind label %L1365
L1371:
  br label %L1366
L1365:
  %t118 = landingpad { ptr, i32 }
          cleanup
  br label %L1364
L1363:
  store i8 1, ptr @__finalize_failed
  br label %L1366
L1367:
  %t119 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t120 = icmp ne i8 %t119, 0
  br i1 %t120, label %L1372, label %L1373, !prof !0
L1372:
  br label %L1361  ; a Finalize propagated an exception
L1373:
  ret void
}


; ============================================================
; FUNCTION Constant_Reference
  ; [turboada-runtime-legacy.ada:6059:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__constant_reference_s2670022814(ptr nonnull readonly dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1, i32 %__level, ptr %__level_result) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_18
  %t13 = load i64, ptr @__rt_cbnd_18
  store i64 %t13, ptr %t12
  %held_s12968 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t61 = alloca ptr
  %t76 = alloca ptr
  %t86 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1375, label %L1374, !prof !1  ; stack extent probe
L1374:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1375
L1375:
  %container_s12966 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s12967 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1376
L1378:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1377
L1376:
  ; [turboada-runtime-legacy.ada:6060:7]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12966)
          to label %L1380 unwind label %L1379
L1380:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_18
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12968, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12968, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1382, label %L1381, !prof !1
L1381:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1378
L1382:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12968)
          to label %L1383 unwind label %L1379
L1383:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6062:9]
  ; RETURN from Constant_Reference
  %t39 = invoke ptr @__ada_sec_stack_alloc(i64 8)  ; the result, built where it is returned
          to label %L1384 unwind label %L1379
L1384:
  %t40 = getelementptr i8, ptr %t39, i64 0  ; field
  ; apply Element_Of (function)
  ; apply Checked (function)
  %t44 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s2447459780(ptr %container_s12966, ptr %position_s12967)
          to label %L1385 unwind label %L1379
L1385:
  %t45 = invoke ptr @sparrow__http__limits__bucket_maps__core__element_of_s2579531981(ptr %t44)
          to label %L1386 unwind label %L1379
L1386:
  %t46 = icmp eq ptr %t45, null
  br i1 %t46, label %L1387, label %L1388, !prof !0
L1387:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  %t48 = inttoptr i64 %t47 to ptr
  store ptr %t48, ptr @__current_exception  ; access check (null dereference)
  %t49 = load ptr, ptr @__pending_detail
  store ptr %t49, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1378
L1388:
  %t41 = getelementptr i8, ptr %t45, i64 0  ; 'Unchecked_Access
  %t50 = icmp eq ptr %t41, null
  br i1 %t50, label %L1389, label %L1390, !prof !0
L1389:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; access check (null exclusion)
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1378
L1390:
  store ptr %t41, ptr %t40
  %t54 = add i32 0, 0  ; static level
  %t55 = load i32, ptr %__level_result  ; the master of the call
  %t56 = icmp sgt i32 %t54, %t55
  br i1 %t56, label %L1391, label %L1392, !prof !0
L1391:
  %t57 = ptrtoint ptr @__exc.program_error to i64
  %t58 = inttoptr i64 %t57 to ptr
  store ptr %t58, ptr @__current_exception  ; accessibility check
  %t59 = load ptr, ptr @__pending_detail
  store ptr %t59, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1378
L1392:
  store i32 %t54, ptr %__level_result  ; the level of the value returned
  %t60 = call ptr @__ada_master_current()
  store ptr %t60, ptr %t61
  br label %L1393
L1395:
  %t62 = load ptr, ptr %t61
  call void @__ada_master_unwind(ptr %t62)
  br label %L1394
L1393:
  br label %L1397
L1397:
  %t63 = load i32, ptr %t5
  switch i32 %t63, label %L1398 [ i32 1, label %L1399 ]
L1399:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12968)
          to label %L1400 unwind label %L1396
L1400:
  br label %L1397
L1396:
  %t66 = landingpad { ptr, i32 }
          cleanup
  br label %L1395
L1394:
  store i8 1, ptr @__finalize_failed
  br label %L1397
L1398:
  %t67 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L1401, label %L1402, !prof !0
L1401:
  %t69 = ptrtoint ptr @__exc.program_error to i64
  %t70 = inttoptr i64 %t69 to ptr
  store ptr %t70, ptr @__current_exception  ; a Finalize propagated an exception
  %t71 = load ptr, ptr @__pending_detail
  store ptr %t71, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1378
L1402:
  ret ptr %t39
L1379:
  %t72 = landingpad { ptr, i32 }
          cleanup
  br label %L1378
L1377:
  %t73 = call i64 @__ada_current_exception()
  %t74 = load ptr, ptr @__reported_detail
  %t75 = call ptr @__ada_master_current()
  store ptr %t75, ptr %t76
  br label %L1404
L1406:
  %t77 = load ptr, ptr %t76
  call void @__ada_master_unwind(ptr %t77)
  br label %L1405
L1404:
  br label %L1408
L1408:
  %t78 = load i32, ptr %t5
  switch i32 %t78, label %L1409 [ i32 1, label %L1410 ]
L1410:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12968)
          to label %L1411 unwind label %L1407
L1411:
  br label %L1408
L1407:
  %t81 = landingpad { ptr, i32 }
          cleanup
  br label %L1406
L1405:
  store i8 1, ptr @__finalize_failed
  br label %L1408
L1409:
  %t82 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t83 = icmp ne i8 %t82, 0
  br i1 %t83, label %L1412, label %L1413, !prof !0
L1412:
  br label %L1414
L1414:
  %t84 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t84)  ; a Finalize propagated an exception
  unreachable
L1413:
  store ptr %t74, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t73)  ; propagates after finalization
  unreachable
L1403:
  %t85 = call ptr @__ada_master_current()
  store ptr %t85, ptr %t86
  br label %L1415
L1417:
  %t87 = load ptr, ptr %t86
  call void @__ada_master_unwind(ptr %t87)
  br label %L1416
L1415:
  br label %L1419
L1419:
  %t88 = load i32, ptr %t5
  switch i32 %t88, label %L1420 [ i32 1, label %L1421 ]
L1421:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12968)
          to label %L1422 unwind label %L1418
L1422:
  br label %L1419
L1418:
  %t91 = landingpad { ptr, i32 }
          cleanup
  br label %L1417
L1416:
  store i8 1, ptr @__finalize_failed
  br label %L1419
L1420:
  %t92 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L1423, label %L1424, !prof !0
L1423:
  br label %L1414  ; a Finalize propagated an exception
L1424:
  br label %L1414  ; missing return
}


; ============================================================
; FUNCTION Reference
  ; [turboada-runtime-legacy.ada:6064:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__reference_s4078682797(ptr nonnull noalias dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1, i32 %__level, ptr %__level_result) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_19
  %t13 = load i64, ptr @__rt_cbnd_19
  store i64 %t13, ptr %t12
  %held_s12971 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t61 = alloca ptr
  %t76 = alloca ptr
  %t86 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1426, label %L1425, !prof !1  ; stack extent probe
L1425:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1426
L1426:
  %container_s12969 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s12970 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1427
L1429:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1428
L1427:
  ; [turboada-runtime-legacy.ada:6065:7]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12969)
          to label %L1431 unwind label %L1430
L1431:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_19
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12971, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12971, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1433, label %L1432, !prof !1
L1432:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1429
L1433:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12971)
          to label %L1434 unwind label %L1430
L1434:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6067:9]
  ; RETURN from Reference
  %t39 = invoke ptr @__ada_sec_stack_alloc(i64 8)  ; the result, built where it is returned
          to label %L1435 unwind label %L1430
L1435:
  %t40 = getelementptr i8, ptr %t39, i64 0  ; field
  ; apply Element_Of (function)
  ; apply Checked (function)
  %t44 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s2447459780(ptr %container_s12969, ptr %position_s12970)
          to label %L1436 unwind label %L1430
L1436:
  %t45 = invoke ptr @sparrow__http__limits__bucket_maps__core__element_of_s2579531981(ptr %t44)
          to label %L1437 unwind label %L1430
L1437:
  %t46 = icmp eq ptr %t45, null
  br i1 %t46, label %L1438, label %L1439, !prof !0
L1438:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  %t48 = inttoptr i64 %t47 to ptr
  store ptr %t48, ptr @__current_exception  ; access check (null dereference)
  %t49 = load ptr, ptr @__pending_detail
  store ptr %t49, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1429
L1439:
  %t41 = getelementptr i8, ptr %t45, i64 0  ; 'Unchecked_Access
  %t50 = icmp eq ptr %t41, null
  br i1 %t50, label %L1440, label %L1441, !prof !0
L1440:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; access check (null exclusion)
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1429
L1441:
  store ptr %t41, ptr %t40
  %t54 = add i32 0, 0  ; static level
  %t55 = load i32, ptr %__level_result  ; the master of the call
  %t56 = icmp sgt i32 %t54, %t55
  br i1 %t56, label %L1442, label %L1443, !prof !0
L1442:
  %t57 = ptrtoint ptr @__exc.program_error to i64
  %t58 = inttoptr i64 %t57 to ptr
  store ptr %t58, ptr @__current_exception  ; accessibility check
  %t59 = load ptr, ptr @__pending_detail
  store ptr %t59, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1429
L1443:
  store i32 %t54, ptr %__level_result  ; the level of the value returned
  %t60 = call ptr @__ada_master_current()
  store ptr %t60, ptr %t61
  br label %L1444
L1446:
  %t62 = load ptr, ptr %t61
  call void @__ada_master_unwind(ptr %t62)
  br label %L1445
L1444:
  br label %L1448
L1448:
  %t63 = load i32, ptr %t5
  switch i32 %t63, label %L1449 [ i32 1, label %L1450 ]
L1450:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12971)
          to label %L1451 unwind label %L1447
L1451:
  br label %L1448
L1447:
  %t66 = landingpad { ptr, i32 }
          cleanup
  br label %L1446
L1445:
  store i8 1, ptr @__finalize_failed
  br label %L1448
L1449:
  %t67 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L1452, label %L1453, !prof !0
L1452:
  %t69 = ptrtoint ptr @__exc.program_error to i64
  %t70 = inttoptr i64 %t69 to ptr
  store ptr %t70, ptr @__current_exception  ; a Finalize propagated an exception
  %t71 = load ptr, ptr @__pending_detail
  store ptr %t71, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1429
L1453:
  ret ptr %t39
L1430:
  %t72 = landingpad { ptr, i32 }
          cleanup
  br label %L1429
L1428:
  %t73 = call i64 @__ada_current_exception()
  %t74 = load ptr, ptr @__reported_detail
  %t75 = call ptr @__ada_master_current()
  store ptr %t75, ptr %t76
  br label %L1455
L1457:
  %t77 = load ptr, ptr %t76
  call void @__ada_master_unwind(ptr %t77)
  br label %L1456
L1455:
  br label %L1459
L1459:
  %t78 = load i32, ptr %t5
  switch i32 %t78, label %L1460 [ i32 1, label %L1461 ]
L1461:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12971)
          to label %L1462 unwind label %L1458
L1462:
  br label %L1459
L1458:
  %t81 = landingpad { ptr, i32 }
          cleanup
  br label %L1457
L1456:
  store i8 1, ptr @__finalize_failed
  br label %L1459
L1460:
  %t82 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t83 = icmp ne i8 %t82, 0
  br i1 %t83, label %L1463, label %L1464, !prof !0
L1463:
  br label %L1465
L1465:
  %t84 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t84)  ; a Finalize propagated an exception
  unreachable
L1464:
  store ptr %t74, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t73)  ; propagates after finalization
  unreachable
L1454:
  %t85 = call ptr @__ada_master_current()
  store ptr %t85, ptr %t86
  br label %L1466
L1468:
  %t87 = load ptr, ptr %t86
  call void @__ada_master_unwind(ptr %t87)
  br label %L1467
L1466:
  br label %L1470
L1470:
  %t88 = load i32, ptr %t5
  switch i32 %t88, label %L1471 [ i32 1, label %L1472 ]
L1472:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12971)
          to label %L1473 unwind label %L1469
L1473:
  br label %L1470
L1469:
  %t91 = landingpad { ptr, i32 }
          cleanup
  br label %L1468
L1467:
  store i8 1, ptr @__finalize_failed
  br label %L1470
L1471:
  %t92 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L1474, label %L1475, !prof !0
L1474:
  br label %L1465  ; a Finalize propagated an exception
L1475:
  br label %L1465  ; missing return
}


; ============================================================
; FUNCTION Constant_Reference
  ; [turboada-runtime-legacy.ada:6069:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__constant_reference_s2599938246(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1, i32 %__level, ptr %__level_result) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s12973 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_20
  %t13 = load i64, ptr @__rt_cbnd_20
  store i64 %t13, ptr %t12
  %held_s12974 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t61 = alloca ptr
  %t76 = alloca ptr
  %t86 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1477, label %L1476, !prof !1  ; stack extent probe
L1476:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1477
L1477:
  %container_s12972 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12973
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1478
L1480:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1479
L1478:
  ; [turboada-runtime-legacy.ada:6070:7]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12972)
          to label %L1482 unwind label %L1481
L1482:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_20
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12974, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12974, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1484, label %L1483, !prof !1
L1483:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1480
L1484:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12974)
          to label %L1485 unwind label %L1481
L1485:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6072:9]
  ; RETURN from Constant_Reference
  %t39 = invoke ptr @__ada_sec_stack_alloc(i64 8)  ; the result, built where it is returned
          to label %L1486 unwind label %L1481
L1486:
  %t40 = getelementptr i8, ptr %t39, i64 0  ; field
  ; apply Element_Of (function)
  ; apply Found (function)
  %t43 = load {ptr, ptr}, ptr %key_s12973
  %t44 = invoke ptr @sparrow__http__limits__bucket_maps__core__found_s3361585900(ptr %container_s12972, {ptr, ptr} %t43)
          to label %L1487 unwind label %L1481
L1487:
  %t45 = invoke ptr @sparrow__http__limits__bucket_maps__core__element_of_s2579531981(ptr %t44)
          to label %L1488 unwind label %L1481
L1488:
  %t46 = icmp eq ptr %t45, null
  br i1 %t46, label %L1489, label %L1490, !prof !0
L1489:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  %t48 = inttoptr i64 %t47 to ptr
  store ptr %t48, ptr @__current_exception  ; access check (null dereference)
  %t49 = load ptr, ptr @__pending_detail
  store ptr %t49, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1480
L1490:
  %t41 = getelementptr i8, ptr %t45, i64 0  ; 'Unchecked_Access
  %t50 = icmp eq ptr %t41, null
  br i1 %t50, label %L1491, label %L1492, !prof !0
L1491:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; access check (null exclusion)
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1480
L1492:
  store ptr %t41, ptr %t40
  %t54 = add i32 0, 0  ; static level
  %t55 = load i32, ptr %__level_result  ; the master of the call
  %t56 = icmp sgt i32 %t54, %t55
  br i1 %t56, label %L1493, label %L1494, !prof !0
L1493:
  %t57 = ptrtoint ptr @__exc.program_error to i64
  %t58 = inttoptr i64 %t57 to ptr
  store ptr %t58, ptr @__current_exception  ; accessibility check
  %t59 = load ptr, ptr @__pending_detail
  store ptr %t59, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1480
L1494:
  store i32 %t54, ptr %__level_result  ; the level of the value returned
  %t60 = call ptr @__ada_master_current()
  store ptr %t60, ptr %t61
  br label %L1495
L1497:
  %t62 = load ptr, ptr %t61
  call void @__ada_master_unwind(ptr %t62)
  br label %L1496
L1495:
  br label %L1499
L1499:
  %t63 = load i32, ptr %t5
  switch i32 %t63, label %L1500 [ i32 1, label %L1501 ]
L1501:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12974)
          to label %L1502 unwind label %L1498
L1502:
  br label %L1499
L1498:
  %t66 = landingpad { ptr, i32 }
          cleanup
  br label %L1497
L1496:
  store i8 1, ptr @__finalize_failed
  br label %L1499
L1500:
  %t67 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L1503, label %L1504, !prof !0
L1503:
  %t69 = ptrtoint ptr @__exc.program_error to i64
  %t70 = inttoptr i64 %t69 to ptr
  store ptr %t70, ptr @__current_exception  ; a Finalize propagated an exception
  %t71 = load ptr, ptr @__pending_detail
  store ptr %t71, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1480
L1504:
  ret ptr %t39
L1481:
  %t72 = landingpad { ptr, i32 }
          cleanup
  br label %L1480
L1479:
  %t73 = call i64 @__ada_current_exception()
  %t74 = load ptr, ptr @__reported_detail
  %t75 = call ptr @__ada_master_current()
  store ptr %t75, ptr %t76
  br label %L1506
L1508:
  %t77 = load ptr, ptr %t76
  call void @__ada_master_unwind(ptr %t77)
  br label %L1507
L1506:
  br label %L1510
L1510:
  %t78 = load i32, ptr %t5
  switch i32 %t78, label %L1511 [ i32 1, label %L1512 ]
L1512:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12974)
          to label %L1513 unwind label %L1509
L1513:
  br label %L1510
L1509:
  %t81 = landingpad { ptr, i32 }
          cleanup
  br label %L1508
L1507:
  store i8 1, ptr @__finalize_failed
  br label %L1510
L1511:
  %t82 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t83 = icmp ne i8 %t82, 0
  br i1 %t83, label %L1514, label %L1515, !prof !0
L1514:
  br label %L1516
L1516:
  %t84 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t84)  ; a Finalize propagated an exception
  unreachable
L1515:
  store ptr %t74, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t73)  ; propagates after finalization
  unreachable
L1505:
  %t85 = call ptr @__ada_master_current()
  store ptr %t85, ptr %t86
  br label %L1517
L1519:
  %t87 = load ptr, ptr %t86
  call void @__ada_master_unwind(ptr %t87)
  br label %L1518
L1517:
  br label %L1521
L1521:
  %t88 = load i32, ptr %t5
  switch i32 %t88, label %L1522 [ i32 1, label %L1523 ]
L1523:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12974)
          to label %L1524 unwind label %L1520
L1524:
  br label %L1521
L1520:
  %t91 = landingpad { ptr, i32 }
          cleanup
  br label %L1519
L1518:
  store i8 1, ptr @__finalize_failed
  br label %L1521
L1522:
  %t92 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L1525, label %L1526, !prof !0
L1525:
  br label %L1516  ; a Finalize propagated an exception
L1526:
  br label %L1516  ; missing return
}


; ============================================================
; FUNCTION Reference
  ; [turboada-runtime-legacy.ada:6074:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__reference_s3562117573(ptr nonnull noalias dereferenceable(16) %p0, {ptr, ptr} %p1, i32 %__level, ptr %__level_result) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s12976 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_21
  %t13 = load i64, ptr @__rt_cbnd_21
  store i64 %t13, ptr %t12
  %held_s12977 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t61 = alloca ptr
  %t76 = alloca ptr
  %t86 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1528, label %L1527, !prof !1  ; stack extent probe
L1527:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1528
L1528:
  %container_s12975 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12976
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1529
L1531:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1530
L1529:
  ; [turboada-runtime-legacy.ada:6075:7]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12975)
          to label %L1533 unwind label %L1532
L1533:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_21
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s12977, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s12977, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1535, label %L1534, !prof !1
L1534:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1531
L1535:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s12977)
          to label %L1536 unwind label %L1532
L1536:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6077:9]
  ; RETURN from Reference
  %t39 = invoke ptr @__ada_sec_stack_alloc(i64 8)  ; the result, built where it is returned
          to label %L1537 unwind label %L1532
L1537:
  %t40 = getelementptr i8, ptr %t39, i64 0  ; field
  ; apply Element_Of (function)
  ; apply Found (function)
  %t43 = load {ptr, ptr}, ptr %key_s12976
  %t44 = invoke ptr @sparrow__http__limits__bucket_maps__core__found_s3361585900(ptr %container_s12975, {ptr, ptr} %t43)
          to label %L1538 unwind label %L1532
L1538:
  %t45 = invoke ptr @sparrow__http__limits__bucket_maps__core__element_of_s2579531981(ptr %t44)
          to label %L1539 unwind label %L1532
L1539:
  %t46 = icmp eq ptr %t45, null
  br i1 %t46, label %L1540, label %L1541, !prof !0
L1540:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  %t48 = inttoptr i64 %t47 to ptr
  store ptr %t48, ptr @__current_exception  ; access check (null dereference)
  %t49 = load ptr, ptr @__pending_detail
  store ptr %t49, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1531
L1541:
  %t41 = getelementptr i8, ptr %t45, i64 0  ; 'Unchecked_Access
  %t50 = icmp eq ptr %t41, null
  br i1 %t50, label %L1542, label %L1543, !prof !0
L1542:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; access check (null exclusion)
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1531
L1543:
  store ptr %t41, ptr %t40
  %t54 = add i32 0, 0  ; static level
  %t55 = load i32, ptr %__level_result  ; the master of the call
  %t56 = icmp sgt i32 %t54, %t55
  br i1 %t56, label %L1544, label %L1545, !prof !0
L1544:
  %t57 = ptrtoint ptr @__exc.program_error to i64
  %t58 = inttoptr i64 %t57 to ptr
  store ptr %t58, ptr @__current_exception  ; accessibility check
  %t59 = load ptr, ptr @__pending_detail
  store ptr %t59, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1531
L1545:
  store i32 %t54, ptr %__level_result  ; the level of the value returned
  %t60 = call ptr @__ada_master_current()
  store ptr %t60, ptr %t61
  br label %L1546
L1548:
  %t62 = load ptr, ptr %t61
  call void @__ada_master_unwind(ptr %t62)
  br label %L1547
L1546:
  br label %L1550
L1550:
  %t63 = load i32, ptr %t5
  switch i32 %t63, label %L1551 [ i32 1, label %L1552 ]
L1552:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12977)
          to label %L1553 unwind label %L1549
L1553:
  br label %L1550
L1549:
  %t66 = landingpad { ptr, i32 }
          cleanup
  br label %L1548
L1547:
  store i8 1, ptr @__finalize_failed
  br label %L1550
L1551:
  %t67 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L1554, label %L1555, !prof !0
L1554:
  %t69 = ptrtoint ptr @__exc.program_error to i64
  %t70 = inttoptr i64 %t69 to ptr
  store ptr %t70, ptr @__current_exception  ; a Finalize propagated an exception
  %t71 = load ptr, ptr @__pending_detail
  store ptr %t71, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1531
L1555:
  ret ptr %t39
L1532:
  %t72 = landingpad { ptr, i32 }
          cleanup
  br label %L1531
L1530:
  %t73 = call i64 @__ada_current_exception()
  %t74 = load ptr, ptr @__reported_detail
  %t75 = call ptr @__ada_master_current()
  store ptr %t75, ptr %t76
  br label %L1557
L1559:
  %t77 = load ptr, ptr %t76
  call void @__ada_master_unwind(ptr %t77)
  br label %L1558
L1557:
  br label %L1561
L1561:
  %t78 = load i32, ptr %t5
  switch i32 %t78, label %L1562 [ i32 1, label %L1563 ]
L1563:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12977)
          to label %L1564 unwind label %L1560
L1564:
  br label %L1561
L1560:
  %t81 = landingpad { ptr, i32 }
          cleanup
  br label %L1559
L1558:
  store i8 1, ptr @__finalize_failed
  br label %L1561
L1562:
  %t82 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t83 = icmp ne i8 %t82, 0
  br i1 %t83, label %L1565, label %L1566, !prof !0
L1565:
  br label %L1567
L1567:
  %t84 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t84)  ; a Finalize propagated an exception
  unreachable
L1566:
  store ptr %t74, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t73)  ; propagates after finalization
  unreachable
L1556:
  %t85 = call ptr @__ada_master_current()
  store ptr %t85, ptr %t86
  br label %L1568
L1570:
  %t87 = load ptr, ptr %t86
  call void @__ada_master_unwind(ptr %t87)
  br label %L1569
L1568:
  br label %L1572
L1572:
  %t88 = load i32, ptr %t5
  switch i32 %t88, label %L1573 [ i32 1, label %L1574 ]
L1574:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s12977)
          to label %L1575 unwind label %L1571
L1575:
  br label %L1572
L1571:
  %t91 = landingpad { ptr, i32 }
          cleanup
  br label %L1570
L1569:
  store i8 1, ptr @__finalize_failed
  br label %L1572
L1573:
  %t92 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L1576, label %L1577, !prof !0
L1576:
  br label %L1567  ; a Finalize propagated an exception
L1577:
  br label %L1567  ; missing return
}


; ============================================================
; PROCEDURE Fill
  ; [turboada-runtime-legacy.ada:6079:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__fill_s3469665729(ptr nonnull noalias dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1) {
entry:
  %t25 = alloca ptr  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1579, label %L1578, !prof !1  ; stack extent probe
L1578:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1579
L1579:
  %target_s12979 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %source_s12980 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6081:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (function)
  %t6 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %target_s12979)
  ; apply Data (function)
  %t8 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %source_s12980)
  %t9 = icmp eq ptr %t6, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L1581, label %L1582  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1581:
  ; [turboada-runtime-legacy.ada:6081:49]
  ; RETURN from Fill
  ret void
L1582:
  br label %L1580
  ; -- END IF
L1580:
  ; [turboada-runtime-legacy.ada:6082:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  ; apply Data (function)
  %t13 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %source_s12980)
  %t14 = call i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t13)
  %t16 = getelementptr i8, ptr %target_s12979, i64 0  ; field
  %t17 = load i32, ptr %t16  ; .Limit
  %t18 = icmp sgt i32 %t14, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L1584, label %L1585  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1584:
  ; [turboada-runtime-legacy.ada:6082:57]
  ; RAISE ada__containers__capacity_error
  %t21 = ptrtoint ptr @__exc.ada__containers__capacity_error to i64
  call void @__ada_raise(i64 %t21)  ; raise statement
  unreachable
L1585:
  br label %L1583
  ; -- END IF
L1583:
  ; [turboada-runtime-legacy.ada:6083:11]
  ; CALL Assign
  ; apply Assign (procedure)
  %t23 = getelementptr i8, ptr %target_s12979, i64 4  ; field
  %t24 = getelementptr i8, ptr %t23, i64 4  ; field
  %t26 = load ptr, ptr %t24
  store ptr %t26, ptr %t25  ; copy-in
  ; apply Data (function)
  %t28 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %source_s12980)
  call void @sparrow__http__limits__bucket_maps__core__table__assign_s2267642585(ptr %t25, ptr %t28)
  %t29 = load ptr, ptr %t25  ; copy-out
  store ptr %t29, ptr %t24  ; OUT param copy-back
  ret void
}


; ============================================================
; PROCEDURE Assign
  ; [turboada-runtime-legacy.ada:6085:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__assign_s3469665729(ptr nonnull noalias dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [16 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_22
  %t13 = load i64, ptr @__rt_cbnd_22
  store i64 %t13, ptr %t12
  %t17 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_23
  %t18 = load i64, ptr @__rt_cbnd_23
  store i64 %t18, ptr %t17
  %held_s12983 = alloca [18 x i8], align 8  ; record type
  %t51 = alloca ptr
  %t54 = alloca i8
  %t57 = alloca ptr
  %t60 = alloca i8
  %t72 = alloca ptr
  %t82 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1587, label %L1586, !prof !1  ; stack extent probe
L1586:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1587
L1587:
  %target_s12981 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %source_s12982 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1588
L1590:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1589
L1588:
  ; [turboada-runtime-legacy.ada:6085:63]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %target_s12981)
          to label %L1592 unwind label %L1591
L1592:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_22
  store i64 %t11, ptr %t12
  ; apply Lock (function)
  %t15 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %source_s12982)
          to label %L1593 unwind label %L1591
L1593:
  %t16 = ptrtoint ptr %t15 to i64
  store i64 %t16, ptr @__rt_cbnd_23
  store i64 %t16, ptr %t17
  %t19 = getelementptr i8, ptr %held_s12983, i64 0
  call void @llvm.memset.p0.i64(ptr %t19, i8 0, i64 18, i1 false)  ; cleared
  %t20 = getelementptr i8, ptr %held_s12983, i64 0
  %t21 = load i64, ptr %t12
  %t22 = inttoptr i64 %t21 to ptr
  %t23 = getelementptr i8, ptr %t20, i64 0  ; field
  store ptr %t22, ptr %t23  ; .Lock
  %t27 = sext i8 0 to i32
  %t28 = icmp sge i32 %t27, 0
  %t29 = icmp sle i32 %t27, 2
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L1595, label %L1594, !prof !1
L1594:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  %t32 = inttoptr i64 %t31 to ptr
  store ptr %t32, ptr @__current_exception  ; bound check
  %t33 = load ptr, ptr @__pending_detail
  store ptr %t33, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1590
L1595:
  %t34 = getelementptr i8, ptr %t20, i64 8  ; field
  store i8 0, ptr %t34  ; .Mode
  %t35 = load i64, ptr %t17
  %t36 = inttoptr i64 %t35 to ptr
  %t37 = getelementptr i8, ptr %t20, i64 9  ; field
  store ptr %t36, ptr %t37  ; .Other
  %t41 = sext i8 1 to i32
  %t42 = icmp sge i32 %t41, 0
  %t43 = icmp sle i32 %t41, 2
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L1597, label %L1596, !prof !1
L1596:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  %t46 = inttoptr i64 %t45 to ptr
  store ptr %t46, ptr @__current_exception  ; bound check
  %t47 = load ptr, ptr @__pending_detail
  store ptr %t47, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1590
L1597:
  %t48 = getelementptr i8, ptr %t20, i64 17  ; field
  store i8 1, ptr %t48  ; .Other_Mode
  %t49 = getelementptr i8, ptr %t20, i64 0  ; field
  %t50 = load ptr, ptr %t49  ; .Lock
  store ptr %t50, ptr %t51
  %t52 = getelementptr i8, ptr %t20, i64 8  ; field
  %t53 = load i8, ptr %t52  ; .Mode
  store i8 %t53, ptr %t54
  %t55 = getelementptr i8, ptr %t20, i64 9  ; field
  %t56 = load ptr, ptr %t55  ; .Other
  store ptr %t56, ptr %t57
  %t58 = getelementptr i8, ptr %t20, i64 17  ; field
  %t59 = load i8, ptr %t58  ; .Other_Mode
  store i8 %t59, ptr %t60
  %t61 = getelementptr i8, ptr %t20, i64 0  ; Lock disc bind
  %t62 = getelementptr i8, ptr %t20, i64 8  ; Mode disc bind
  %t63 = getelementptr i8, ptr %t20, i64 9  ; Other disc bind
  %t64 = getelementptr i8, ptr %t20, i64 17  ; Other_Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.initialize(ptr %held_s12983)
          to label %L1598 unwind label %L1591
L1598:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6085:136]
  ; CALL Fill
  ; apply Fill (procedure)
  invoke void @sparrow__http__limits__bucket_maps__core__fill_s3469665729(ptr %target_s12981, ptr %source_s12982)
          to label %L1599 unwind label %L1591
L1599:
  br label %L1600
L1591:
  %t68 = landingpad { ptr, i32 }
          cleanup
  br label %L1590
L1589:
  %t69 = call i64 @__ada_current_exception()
  %t70 = load ptr, ptr @__reported_detail
  %t71 = call ptr @__ada_master_current()
  store ptr %t71, ptr %t72
  br label %L1601
L1603:
  %t73 = load ptr, ptr %t72
  call void @__ada_master_unwind(ptr %t73)
  br label %L1602
L1601:
  br label %L1605
L1605:
  %t74 = load i32, ptr %t5
  switch i32 %t74, label %L1606 [ i32 1, label %L1607 ]
L1607:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s12983)
          to label %L1608 unwind label %L1604
L1608:
  br label %L1605
L1604:
  %t77 = landingpad { ptr, i32 }
          cleanup
  br label %L1603
L1602:
  store i8 1, ptr @__finalize_failed
  br label %L1605
L1606:
  %t78 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t79 = icmp ne i8 %t78, 0
  br i1 %t79, label %L1609, label %L1610, !prof !0
L1609:
  br label %L1611
L1611:
  %t80 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t80)  ; a Finalize propagated an exception
  unreachable
L1610:
  store ptr %t70, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t69)  ; propagates after finalization
  unreachable
L1600:
  %t81 = call ptr @__ada_master_current()
  store ptr %t81, ptr %t82
  br label %L1612
L1614:
  %t83 = load ptr, ptr %t82
  call void @__ada_master_unwind(ptr %t83)
  br label %L1613
L1612:
  br label %L1616
L1616:
  %t84 = load i32, ptr %t5
  switch i32 %t84, label %L1617 [ i32 1, label %L1618 ]
L1618:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s12983)
          to label %L1619 unwind label %L1615
L1619:
  br label %L1616
L1615:
  %t87 = landingpad { ptr, i32 }
          cleanup
  br label %L1614
L1613:
  store i8 1, ptr @__finalize_failed
  br label %L1616
L1617:
  %t88 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L1620, label %L1621, !prof !0
L1620:
  br label %L1611  ; a Finalize propagated an exception
L1621:
  ret void
}


; ============================================================
; FUNCTION Copy
  ; [turboada-runtime-legacy.ada:6086:7]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__core__copy_s3037220225(ptr nonnull readonly dereferenceable(16) %p0, i32 %p1, i32 %p2) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %capacity_s12985 = alloca i32
  %limit_s12986 = alloca i32
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t11 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_24
  %t12 = load i64, ptr @__rt_cbnd_24
  store i64 %t12, ptr %t11
  %result_s12987 = alloca [16 x i8], align 8  ; record type
  %t28 = alloca i32
  %t63 = alloca ptr  ; copy-in/copy-out temp
  %t71 = alloca ptr
  %t83 = alloca ptr
  %t93 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1623, label %L1622, !prof !1  ; stack extent probe
L1622:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1623
L1623:
  %source_s12984 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %capacity_s12985
  store i32 %p2, ptr %limit_s12986
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1624
L1626:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1625
L1624:
  ; [turboada-runtime-legacy.ada:6087:9]
  ; VAR Result : ptr
  %t9 = load i32, ptr %limit_s12986
  %t10 = sext i32 %t9 to i64
  store i64 %t10, ptr @__rt_cbnd_24
  store i64 %t10, ptr %t11
  %t13 = getelementptr i8, ptr %result_s12987, i64 0
  call void @llvm.memset.p0.i64(ptr %t13, i8 0, i64 16, i1 false)  ; cleared
  %t14 = getelementptr i8, ptr %result_s12987, i64 0
  %t15 = load i64, ptr %t11
  %t16 = trunc i64 %t15 to i32
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L1629, label %L1628, !prof !1
L1628:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  %t23 = inttoptr i64 %t22 to ptr
  store ptr %t23, ptr @__current_exception  ; bound check
  %t24 = load ptr, ptr @__pending_detail
  store ptr %t24, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1626
L1629:
  %t25 = getelementptr i8, ptr %t14, i64 0  ; field
  store i32 %t16, ptr %t25  ; .Limit
  %t26 = getelementptr i8, ptr %t14, i64 0  ; field
  %t27 = load i32, ptr %t26  ; .Limit
  store i32 %t27, ptr %t28
  %t29 = getelementptr i8, ptr %t14, i64 0  ; Limit disc bind
  %t30 = getelementptr i8, ptr %t14, i64 4  ; Guard
  call void @llvm.memset.p0.i64(ptr %t30, i8 0, i64 12, i1 false)  ; access subcomponents default to null
  invoke void @sparrow__http__limits__bucket_maps__core__map.initialize(ptr %result_s12987)
          to label %L1630 unwind label %L1627
L1630:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6089:11]
  ; IF statement
  ; -- evaluate condition
  %t33 = load i32, ptr %capacity_s12985
  %t34 = add i32 0, 0
  %t35 = icmp ne i32 %t33, %t34
  %t36 = zext i1 %t35 to i8
  %t37 = icmp ne i8 %t36, 0
  br label %Landthen_check1634
Landthen_check1634:
  br i1 %t37, label %Landthen_right1632, label %Landthen_done1633
Landthen_right1632:
  %t38 = load i32, ptr %capacity_s12985
  ; apply Length (function)
  %t40 = invoke i32 @sparrow__http__limits__bucket_maps__core__length_s3375685480(ptr %source_s12984)
          to label %L1635 unwind label %L1627
L1635:
  %t41 = icmp slt i32 %t38, %t40
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br label %Landthen_merge1636
Landthen_merge1636:
  br label %Landthen_done1633
Landthen_done1633:
  %t44 = phi i1 [ false, %Landthen_check1634 ], [ %t43, %Landthen_merge1636 ]
  %t45 = zext i1 %t44 to i8
  %t46 = icmp ne i8 %t45, 0
  br i1 %t46, label %L1637, label %L1638  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1637:
  ; [turboada-runtime-legacy.ada:6089:69]
  ; RAISE ada__containers__capacity_error
  %t47 = ptrtoint ptr @__exc.ada__containers__capacity_error to i64
  %t48 = inttoptr i64 %t47 to ptr
  store ptr %t48, ptr @__current_exception  ; raise statement
  %t49 = load ptr, ptr @__pending_detail
  store ptr %t49, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1626
L1638:
  br label %L1631
  ; -- END IF
L1631:
  ; [turboada-runtime-legacy.ada:6090:11]
  ; CALL Assign
  ; apply Assign (procedure)
  invoke void @sparrow__http__limits__bucket_maps__core__assign_s3469665729(ptr %result_s12987, ptr %source_s12984)
          to label %L1639 unwind label %L1627
L1639:
  %t52 = load i64, ptr %t11
  %t53 = trunc i64 %t52 to i32
  %t54 = getelementptr i8, ptr %result_s12987, i64 0  ; field
  %t55 = load i32, ptr %t54  ; .Limit
  %t56 = icmp eq i32 %t55, %t53
  br i1 %t56, label %L1641, label %L1640, !prof !1
L1640:
  %t57 = ptrtoint ptr @__exc.constraint_error to i64
  %t58 = inttoptr i64 %t57 to ptr
  store ptr %t58, ptr @__current_exception  ; discriminant check failed
  %t59 = load ptr, ptr @__pending_detail
  store ptr %t59, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1626
L1641:
  ; [turboada-runtime-legacy.ada:6091:11]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t61 = getelementptr i8, ptr %result_s12987, i64 4  ; field
  %t62 = getelementptr i8, ptr %t61, i64 4  ; field
  %t64 = load ptr, ptr %t62
  store ptr %t64, ptr %t63  ; copy-in
  %t65 = load i32, ptr %capacity_s12985
  invoke void @sparrow__http__limits__bucket_maps__core__table__reserve_s2714936982(ptr %t63, i32 %t65)
          to label %L1642 unwind label %L1627
L1642:
  %t66 = load ptr, ptr %t63  ; copy-out
  store ptr %t66, ptr %t62  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:6092:11]
  ; RETURN from Copy
  %t67 = invoke ptr @__ada_sec_stack_alloc(i64 16)  ; the result, built where it is returned
          to label %L1643 unwind label %L1627
L1643:
  call void @llvm.memcpy.p0.p0.i64(ptr %t67, ptr %result_s12987, i64 16, i1 false)  ; record return copy
  %t70 = call ptr @__ada_master_current()
  store ptr %t70, ptr %t71
  br label %L1644
L1646:
  %t72 = load ptr, ptr %t71
  call void @__ada_master_unwind(ptr %t72)
  br label %L1645
L1644:
  br label %L1648
L1648:
  %t73 = load i32, ptr %t5
  switch i32 %t73, label %L1649 [ i32 1, label %L1650 ]
L1650:
  store i32 0, ptr %t5
  br label %L1648
L1645:
  store i8 1, ptr @__finalize_failed
  br label %L1648
L1649:
  %t74 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t75 = icmp ne i8 %t74, 0
  br i1 %t75, label %L1651, label %L1652, !prof !0
L1651:
  %t76 = ptrtoint ptr @__exc.program_error to i64
  %t77 = inttoptr i64 %t76 to ptr
  store ptr %t77, ptr @__current_exception  ; a Finalize propagated an exception
  %t78 = load ptr, ptr @__pending_detail
  store ptr %t78, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1626
L1652:
  ret ptr %t67
L1627:
  %t79 = landingpad { ptr, i32 }
          cleanup
  br label %L1626
L1625:
  %t80 = call i64 @__ada_current_exception()
  %t81 = load ptr, ptr @__reported_detail
  %t82 = call ptr @__ada_master_current()
  store ptr %t82, ptr %t83
  br label %L1654
L1656:
  %t84 = load ptr, ptr %t83
  call void @__ada_master_unwind(ptr %t84)
  br label %L1655
L1654:
  br label %L1658
L1658:
  %t85 = load i32, ptr %t5
  switch i32 %t85, label %L1659 [ i32 1, label %L1660 ]
L1660:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__map.finalize(ptr %result_s12987)
          to label %L1661 unwind label %L1657
L1661:
  br label %L1658
L1657:
  %t88 = landingpad { ptr, i32 }
          cleanup
  br label %L1656
L1655:
  store i8 1, ptr @__finalize_failed
  br label %L1658
L1659:
  %t89 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t90 = icmp ne i8 %t89, 0
  br i1 %t90, label %L1662, label %L1663, !prof !0
L1662:
  br label %L1664
L1664:
  %t91 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t91)  ; a Finalize propagated an exception
  unreachable
L1663:
  store ptr %t81, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t80)  ; propagates after finalization
  unreachable
L1653:
  %t92 = call ptr @__ada_master_current()
  store ptr %t92, ptr %t93
  br label %L1665
L1667:
  %t94 = load ptr, ptr %t93
  call void @__ada_master_unwind(ptr %t94)
  br label %L1666
L1665:
  br label %L1669
L1669:
  %t95 = load i32, ptr %t5
  switch i32 %t95, label %L1670 [ i32 1, label %L1671 ]
L1671:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__map.finalize(ptr %result_s12987)
          to label %L1672 unwind label %L1668
L1672:
  br label %L1669
L1668:
  %t98 = landingpad { ptr, i32 }
          cleanup
  br label %L1667
L1666:
  store i8 1, ptr @__finalize_failed
  br label %L1669
L1670:
  %t99 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t100 = icmp ne i8 %t99, 0
  br i1 %t100, label %L1673, label %L1674, !prof !0
L1673:
  br label %L1664  ; a Finalize propagated an exception
L1674:
  br label %L1664  ; missing return
}


; ============================================================
; PROCEDURE Move
  ; [turboada-runtime-legacy.ada:6094:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__move_s3469665729(ptr nonnull noalias dereferenceable(16) %p0, ptr nonnull noalias dereferenceable(16) %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [16 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_25
  %t13 = load i64, ptr @__rt_cbnd_25
  store i64 %t13, ptr %t12
  %t17 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_26
  %t18 = load i64, ptr @__rt_cbnd_26
  store i64 %t18, ptr %t17
  %held_s12990 = alloca [18 x i8], align 8  ; record type
  %t51 = alloca ptr
  %t54 = alloca i8
  %t57 = alloca ptr
  %t60 = alloca i8
  %t74 = alloca ptr
  %t100 = alloca ptr  ; copy-in/copy-out temp
  %t105 = alloca ptr  ; copy-in/copy-out temp
  %t113 = alloca ptr
  %t123 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1676, label %L1675, !prof !1  ; stack extent probe
L1675:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1676
L1676:
  %target_s12988 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %source_s12989 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1677
L1679:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1678
L1677:
  ; [turboada-runtime-legacy.ada:6095:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %target_s12988)
          to label %L1681 unwind label %L1680
L1681:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_25
  store i64 %t11, ptr %t12
  ; apply Lock (function)
  %t15 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %source_s12989)
          to label %L1682 unwind label %L1680
L1682:
  %t16 = ptrtoint ptr %t15 to i64
  store i64 %t16, ptr @__rt_cbnd_26
  store i64 %t16, ptr %t17
  %t19 = getelementptr i8, ptr %held_s12990, i64 0
  call void @llvm.memset.p0.i64(ptr %t19, i8 0, i64 18, i1 false)  ; cleared
  %t20 = getelementptr i8, ptr %held_s12990, i64 0
  %t21 = load i64, ptr %t12
  %t22 = inttoptr i64 %t21 to ptr
  %t23 = getelementptr i8, ptr %t20, i64 0  ; field
  store ptr %t22, ptr %t23  ; .Lock
  %t27 = sext i8 0 to i32
  %t28 = icmp sge i32 %t27, 0
  %t29 = icmp sle i32 %t27, 2
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L1684, label %L1683, !prof !1
L1683:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  %t32 = inttoptr i64 %t31 to ptr
  store ptr %t32, ptr @__current_exception  ; bound check
  %t33 = load ptr, ptr @__pending_detail
  store ptr %t33, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1679
L1684:
  %t34 = getelementptr i8, ptr %t20, i64 8  ; field
  store i8 0, ptr %t34  ; .Mode
  %t35 = load i64, ptr %t17
  %t36 = inttoptr i64 %t35 to ptr
  %t37 = getelementptr i8, ptr %t20, i64 9  ; field
  store ptr %t36, ptr %t37  ; .Other
  %t41 = sext i8 0 to i32
  %t42 = icmp sge i32 %t41, 0
  %t43 = icmp sle i32 %t41, 2
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L1686, label %L1685, !prof !1
L1685:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  %t46 = inttoptr i64 %t45 to ptr
  store ptr %t46, ptr @__current_exception  ; bound check
  %t47 = load ptr, ptr @__pending_detail
  store ptr %t47, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1679
L1686:
  %t48 = getelementptr i8, ptr %t20, i64 17  ; field
  store i8 0, ptr %t48  ; .Other_Mode
  %t49 = getelementptr i8, ptr %t20, i64 0  ; field
  %t50 = load ptr, ptr %t49  ; .Lock
  store ptr %t50, ptr %t51
  %t52 = getelementptr i8, ptr %t20, i64 8  ; field
  %t53 = load i8, ptr %t52  ; .Mode
  store i8 %t53, ptr %t54
  %t55 = getelementptr i8, ptr %t20, i64 9  ; field
  %t56 = load ptr, ptr %t55  ; .Other
  store ptr %t56, ptr %t57
  %t58 = getelementptr i8, ptr %t20, i64 17  ; field
  %t59 = load i8, ptr %t58  ; .Other_Mode
  store i8 %t59, ptr %t60
  %t61 = getelementptr i8, ptr %t20, i64 0  ; Lock disc bind
  %t62 = getelementptr i8, ptr %t20, i64 8  ; Mode disc bind
  %t63 = getelementptr i8, ptr %t20, i64 9  ; Other disc bind
  %t64 = getelementptr i8, ptr %t20, i64 17  ; Other_Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.initialize(ptr %held_s12990)
          to label %L1687 unwind label %L1680
L1687:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6097:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (function)
  %t67 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %target_s12988)
          to label %L1689 unwind label %L1680
L1689:
  ; apply Data (function)
  %t69 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %source_s12989)
          to label %L1690 unwind label %L1680
L1690:
  %t70 = icmp eq ptr %t67, %t69
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br i1 %t72, label %L1691, label %L1692  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1691:
  ; [turboada-runtime-legacy.ada:6097:49]
  ; RETURN from Move
  %t73 = call ptr @__ada_master_current()
  store ptr %t73, ptr %t74
  br label %L1693
L1695:
  %t75 = load ptr, ptr %t74
  call void @__ada_master_unwind(ptr %t75)
  br label %L1694
L1693:
  br label %L1697
L1697:
  %t76 = load i32, ptr %t5
  switch i32 %t76, label %L1698 [ i32 1, label %L1699 ]
L1699:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s12990)
          to label %L1700 unwind label %L1696
L1700:
  br label %L1697
L1696:
  %t79 = landingpad { ptr, i32 }
          cleanup
  br label %L1695
L1694:
  store i8 1, ptr @__finalize_failed
  br label %L1697
L1698:
  %t80 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t81 = icmp ne i8 %t80, 0
  br i1 %t81, label %L1701, label %L1702, !prof !0
L1701:
  %t82 = ptrtoint ptr @__exc.program_error to i64
  %t83 = inttoptr i64 %t82 to ptr
  store ptr %t83, ptr @__current_exception  ; a Finalize propagated an exception
  %t84 = load ptr, ptr @__pending_detail
  store ptr %t84, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1679
L1702:
  ret void
L1692:
  br label %L1688
  ; -- END IF
L1688:
  ; [turboada-runtime-legacy.ada:6098:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  ; apply Data (function)
  %t86 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %source_s12989)
          to label %L1704 unwind label %L1680
L1704:
  %t87 = invoke i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t86)
          to label %L1705 unwind label %L1680
L1705:
  %t89 = getelementptr i8, ptr %target_s12988, i64 0  ; field
  %t90 = load i32, ptr %t89  ; .Limit
  %t91 = icmp sgt i32 %t87, %t90
  %t92 = zext i1 %t91 to i8
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L1706, label %L1707  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1706:
  ; [turboada-runtime-legacy.ada:6098:57]
  ; RAISE ada__containers__capacity_error
  %t94 = ptrtoint ptr @__exc.ada__containers__capacity_error to i64
  %t95 = inttoptr i64 %t94 to ptr
  store ptr %t95, ptr @__current_exception  ; raise statement
  %t96 = load ptr, ptr @__pending_detail
  store ptr %t96, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1679
L1707:
  br label %L1703
  ; -- END IF
L1703:
  ; [turboada-runtime-legacy.ada:6099:11]
  ; CALL Move
  ; apply Move (procedure)
  %t98 = getelementptr i8, ptr %target_s12988, i64 4  ; field
  %t99 = getelementptr i8, ptr %t98, i64 4  ; field
  %t101 = load ptr, ptr %t99
  store ptr %t101, ptr %t100  ; copy-in
  %t103 = getelementptr i8, ptr %source_s12989, i64 4  ; field
  %t104 = getelementptr i8, ptr %t103, i64 4  ; field
  %t106 = load ptr, ptr %t104
  store ptr %t106, ptr %t105  ; copy-in
  invoke void @sparrow__http__limits__bucket_maps__core__table__move_s2267642585(ptr %t100, ptr %t105)
          to label %L1708 unwind label %L1680
L1708:
  %t107 = load ptr, ptr %t100  ; copy-out
  store ptr %t107, ptr %t99  ; OUT param copy-back
  %t108 = load ptr, ptr %t105  ; copy-out
  store ptr %t108, ptr %t104  ; OUT param copy-back
  br label %L1709
L1680:
  %t109 = landingpad { ptr, i32 }
          cleanup
  br label %L1679
L1678:
  %t110 = call i64 @__ada_current_exception()
  %t111 = load ptr, ptr @__reported_detail
  %t112 = call ptr @__ada_master_current()
  store ptr %t112, ptr %t113
  br label %L1710
L1712:
  %t114 = load ptr, ptr %t113
  call void @__ada_master_unwind(ptr %t114)
  br label %L1711
L1710:
  br label %L1714
L1714:
  %t115 = load i32, ptr %t5
  switch i32 %t115, label %L1715 [ i32 1, label %L1716 ]
L1716:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s12990)
          to label %L1717 unwind label %L1713
L1717:
  br label %L1714
L1713:
  %t118 = landingpad { ptr, i32 }
          cleanup
  br label %L1712
L1711:
  store i8 1, ptr @__finalize_failed
  br label %L1714
L1715:
  %t119 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t120 = icmp ne i8 %t119, 0
  br i1 %t120, label %L1718, label %L1719, !prof !0
L1718:
  br label %L1720
L1720:
  %t121 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t121)  ; a Finalize propagated an exception
  unreachable
L1719:
  store ptr %t111, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t110)  ; propagates after finalization
  unreachable
L1709:
  %t122 = call ptr @__ada_master_current()
  store ptr %t122, ptr %t123
  br label %L1721
L1723:
  %t124 = load ptr, ptr %t123
  call void @__ada_master_unwind(ptr %t124)
  br label %L1722
L1721:
  br label %L1725
L1725:
  %t125 = load i32, ptr %t5
  switch i32 %t125, label %L1726 [ i32 1, label %L1727 ]
L1727:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s12990)
          to label %L1728 unwind label %L1724
L1728:
  br label %L1725
L1724:
  %t128 = landingpad { ptr, i32 }
          cleanup
  br label %L1723
L1722:
  store i8 1, ptr @__finalize_failed
  br label %L1725
L1726:
  %t129 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t130 = icmp ne i8 %t129, 0
  br i1 %t130, label %L1729, label %L1730, !prof !0
L1729:
  br label %L1720  ; a Finalize propagated an exception
L1730:
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [turboada-runtime-legacy.ada:6101:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__add_s3282710931(ptr nonnull noalias dereferenceable(16) %p0, {ptr, ptr} %p1, ptr nonnull noalias dereferenceable(8) %p2, ptr nonnull noalias dereferenceable(1) %p3) {
entry:
  %key_s12993 = alloca {ptr, ptr}
  %spot_s12996 = alloca ptr, align 8
  %added_s12997 = alloca i8, align 4
  %t18 = alloca ptr  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1732, label %L1731, !prof !1  ; stack extent probe
L1731:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1732
L1732:
  %container_s12992 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12993
  %node_s12994 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %inserted_s12995 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6102:9]
  ; VAR Spot : ptr
  ; apply Find (function)
  ; apply Data (function)
  %t6 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12992)
  %t7 = load {ptr, ptr}, ptr %key_s12993
  %t8 = call ptr @sparrow__http__limits__bucket_maps__core__search__find_s2705207128(ptr %t6, {ptr, ptr} %t7)
  store ptr %t8, ptr %spot_s12996
  ; [turboada-runtime-legacy.ada:6103:9]
  ; CONST Added : i8
  %t9 = load ptr, ptr %spot_s12996
  %t10 = inttoptr i64 0 to ptr
  %t11 = icmp eq ptr %t9, %t10
  %t12 = zext i1 %t11 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t12, ptr %added_s12997
  ; [turboada-runtime-legacy.ada:6105:11]
  ; IF statement
  ; -- evaluate condition
  %t13 = load i8, ptr %added_s12997
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L1734, label %L1735  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1734:
  ; [turboada-runtime-legacy.ada:6106:13]
  ; CALL Ready
  ; apply Ready (procedure)
  %t16 = getelementptr i8, ptr %container_s12992, i64 4  ; field
  %t17 = getelementptr i8, ptr %t16, i64 4  ; field
  %t19 = load ptr, ptr %t17
  store ptr %t19, ptr %t18  ; copy-in
  ; apply Length (function)
  ; apply Data (function)
  %t21 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12992)
  %t22 = call i32 @sparrow__http__limits__bucket_maps__core__table__length_s2322600424(ptr %t21)
  %t24 = getelementptr i8, ptr %container_s12992, i64 0  ; field
  %t25 = load i32, ptr %t24  ; .Limit
  %t26 = icmp sge i32 %t22, %t25
  %t27 = zext i1 %t26 to i8
  call void @sparrow__http__limits__bucket_maps__core__table__ready_s3025334830(ptr %t18, i8 %t27)
  %t28 = load ptr, ptr %t18  ; copy-out
  store ptr %t28, ptr %t17  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:6107:13]
  ; ASSIGN Spot :=
  %t30 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__bucket_maps__core__table__node_access, i64 36)  ; collection pool
  %t31 = getelementptr i8, ptr %t30, i64 0  ; field
  %t32 = inttoptr i64 0 to ptr
  store ptr %t32, ptr %t31
  %t33 = getelementptr i8, ptr %t30, i64 8  ; field
  ; apply Hash (function)
  %t34 = load {ptr, ptr}, ptr %key_s12993
  %t35 = call i32 @sparrow__strings__hash_s2236311633({ptr, ptr} %t34)
  store i32 %t35, ptr %t33
  %t36 = getelementptr i8, ptr %t30, i64 12  ; field
  %t37 = getelementptr i8, ptr %t36, i64 0  ; field
  ; apply Store (function)
  %t38 = load {ptr, ptr}, ptr %key_s12993
  %t39 = call {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__store_s2990097545({ptr, ptr} %t38)
  store {ptr, ptr} %t39, ptr %t37
  %t40 = getelementptr i8, ptr %t36, i64 16  ; Element
  store ptr null, ptr %t40  ; access default = null
  %t41 = add i32 0, 0  ; null, which designates nothing
  %t42 = add i32 0, 0  ; static level
  %t43 = icmp sgt i32 %t41, %t42
  br i1 %t43, label %L1736, label %L1737, !prof !0
L1736:
  br label %L1738
L1738:
  %t44 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t44)  ; accessibility check
  unreachable
L1737:
  store ptr %t30, ptr %spot_s12996  ; assignment
  ; [turboada-runtime-legacy.ada:6108:13]
  ; CALL Link
  ; apply Link (procedure)
  ; apply Data (function)
  %t47 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12992)
  %t48 = load ptr, ptr %spot_s12996
  call void @sparrow__http__limits__bucket_maps__core__table__link_s3217539546(ptr %t47, ptr %t48)
  br label %L1733
L1735:
  br label %L1733
  ; -- END IF
L1733:
  ; [turboada-runtime-legacy.ada:6110:11]
  ; ASSIGN Node :=
  %t49 = load ptr, ptr %spot_s12996
  store ptr %t49, ptr %node_s12994  ; assignment
  ; [turboada-runtime-legacy.ada:6111:11]
  ; ASSIGN Inserted :=
  %t51 = load i8, ptr %added_s12997
  store i8 %t51, ptr %inserted_s12995  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Insert
  ; [turboada-runtime-legacy.ada:6113:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__insert_s3672091099(ptr nonnull noalias dereferenceable(16) %p0, {ptr, ptr} %p1, ptr nonnull readonly dereferenceable(16) %p2, ptr nonnull noalias dereferenceable(16) %p3, ptr nonnull noalias dereferenceable(1) %p4) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s12999 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_27
  %t13 = load i64, ptr @__rt_cbnd_27
  store i64 %t13, ptr %t12
  %held_s13003 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %node_s13004 = alloca ptr, align 8
  %added_s13005 = alloca i8, align 4
  %t42 = alloca ptr  ; copy-in/copy-out temp
  %t45 = alloca i8  ; copy-in/copy-out temp
  %t69 = alloca [16 x i8]  ; record aggregate
  %t82 = alloca ptr
  %t92 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1740, label %L1739, !prof !1  ; stack extent probe
L1739:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1740
L1740:
  %container_s12998 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12999
  %new_item_s13000 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %position_s13001 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %inserted_s13002 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1741
L1743:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1742
L1741:
  ; [turboada-runtime-legacy.ada:6114:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s12998)
          to label %L1745 unwind label %L1744
L1745:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_27
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13003, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13003, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1747, label %L1746, !prof !1
L1746:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1743
L1747:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13003)
          to label %L1748 unwind label %L1744
L1748:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6115:9]
  ; VAR Node : ptr
  store ptr null, ptr %node_s13004  ; default null
  ; [turboada-runtime-legacy.ada:6116:9]
  ; VAR Added : i8
  ; [turboada-runtime-legacy.ada:6118:11]
  ; CALL Add
  ; apply Add (procedure)
  %t40 = load {ptr, ptr}, ptr %key_s12999
  %t43 = load ptr, ptr %node_s13004
  store ptr %t43, ptr %t42  ; copy-in
  invoke void @sparrow__http__limits__bucket_maps__core__add_s3282710931(ptr %container_s12998, {ptr, ptr} %t40, ptr %t42, ptr %t45)
          to label %L1749 unwind label %L1744
L1749:
  %t46 = load ptr, ptr %t42  ; copy-out
  store ptr %t46, ptr %node_s13004  ; OUT param copy-back
  %t47 = load i8, ptr %t45  ; copy-out
  %t50 = sext i8 %t47 to i32
  %t51 = icmp sge i32 %t50, 0
  %t52 = icmp sle i32 %t50, 1
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L1751, label %L1750, !prof !1
L1750:
  %t54 = ptrtoint ptr @__exc.constraint_error to i64
  %t55 = inttoptr i64 %t54 to ptr
  store ptr %t55, ptr @__current_exception  ; bound check
  %t56 = load ptr, ptr @__pending_detail
  store ptr %t56, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1743
L1751:
  store i8 %t47, ptr %added_s13005  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:6119:11]
  ; IF statement
  ; -- evaluate condition
  %t57 = load i8, ptr %added_s13005
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L1753, label %L1754  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1753:
  ; [turboada-runtime-legacy.ada:6119:25]
  ; ASSIGN .Element :=
  %t59 = load ptr, ptr %node_s13004
  %t60 = icmp eq ptr %t59, null
  br i1 %t60, label %L1755, label %L1756, !prof !0
L1755:
  %t61 = ptrtoint ptr @__exc.constraint_error to i64
  %t62 = inttoptr i64 %t61 to ptr
  store ptr %t62, ptr @__current_exception  ; access check (null dereference)
  %t63 = load ptr, ptr @__pending_detail
  store ptr %t63, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1743
L1756:
  %t64 = getelementptr i8, ptr %t59, i64 12  ; field
  %t65 = getelementptr i8, ptr %t64, i64 16  ; field
  ; apply Store (function)
  %t67 = invoke ptr @sparrow__http__limits__bucket_maps__elements__store_s4130521261(ptr %new_item_s13000)
          to label %L1757 unwind label %L1744
L1757:
  store ptr %t67, ptr %t65  ; assignment
  br label %L1752
L1754:
  br label %L1752
  ; -- END IF
L1752:
  ; [turboada-runtime-legacy.ada:6120:11]
  ; ASSIGN Position :=
  %t70 = getelementptr i8, ptr %t69, i64 0  ; field
  ; apply Data (function)
  %t72 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s12998)
          to label %L1758 unwind label %L1744
L1758:
  store ptr %t72, ptr %t70
  %t73 = getelementptr i8, ptr %t69, i64 8  ; field
  %t74 = load ptr, ptr %node_s13004
  store ptr %t74, ptr %t73
  call void @llvm.memmove.p0.p0.i64(ptr %position_s13001, ptr %t69, i64 16, i1 false)
  ; [turboada-runtime-legacy.ada:6121:11]
  ; ASSIGN Inserted :=
  %t76 = load i8, ptr %added_s13005
  store i8 %t76, ptr %inserted_s13002  ; assignment
  br label %L1759
L1744:
  %t78 = landingpad { ptr, i32 }
          cleanup
  br label %L1743
L1742:
  %t79 = call i64 @__ada_current_exception()
  %t80 = load ptr, ptr @__reported_detail
  %t81 = call ptr @__ada_master_current()
  store ptr %t81, ptr %t82
  br label %L1760
L1762:
  %t83 = load ptr, ptr %t82
  call void @__ada_master_unwind(ptr %t83)
  br label %L1761
L1760:
  br label %L1764
L1764:
  %t84 = load i32, ptr %t5
  switch i32 %t84, label %L1765 [ i32 1, label %L1766 ]
L1766:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13003)
          to label %L1767 unwind label %L1763
L1767:
  br label %L1764
L1763:
  %t87 = landingpad { ptr, i32 }
          cleanup
  br label %L1762
L1761:
  store i8 1, ptr @__finalize_failed
  br label %L1764
L1765:
  %t88 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L1768, label %L1769, !prof !0
L1768:
  br label %L1770
L1770:
  %t90 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t90)  ; a Finalize propagated an exception
  unreachable
L1769:
  store ptr %t80, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t79)  ; propagates after finalization
  unreachable
L1759:
  %t91 = call ptr @__ada_master_current()
  store ptr %t91, ptr %t92
  br label %L1771
L1773:
  %t93 = load ptr, ptr %t92
  call void @__ada_master_unwind(ptr %t93)
  br label %L1772
L1771:
  br label %L1775
L1775:
  %t94 = load i32, ptr %t5
  switch i32 %t94, label %L1776 [ i32 1, label %L1777 ]
L1777:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13003)
          to label %L1778 unwind label %L1774
L1778:
  br label %L1775
L1774:
  %t97 = landingpad { ptr, i32 }
          cleanup
  br label %L1773
L1772:
  store i8 1, ptr @__finalize_failed
  br label %L1775
L1776:
  %t98 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t99 = icmp ne i8 %t98, 0
  br i1 %t99, label %L1779, label %L1780, !prof !0
L1779:
  br label %L1770  ; a Finalize propagated an exception
L1780:
  ret void
}


; ============================================================
; PROCEDURE Insert
  ; [turboada-runtime-legacy.ada:6123:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__insert_s4187239776(ptr nonnull noalias dereferenceable(16) %p0, {ptr, ptr} %p1, ptr nonnull noalias dereferenceable(16) %p2, ptr nonnull noalias dereferenceable(1) %p3) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s13007 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_28
  %t13 = load i64, ptr @__rt_cbnd_28
  store i64 %t13, ptr %t12
  %held_s13010 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %node_s13011 = alloca ptr, align 8
  %t42 = alloca ptr  ; copy-in/copy-out temp
  %t45 = alloca i8  ; copy-in/copy-out temp
  %t58 = alloca [16 x i8]  ; record aggregate
  %t69 = alloca ptr
  %t79 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1782, label %L1781, !prof !1  ; stack extent probe
L1781:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1782
L1782:
  %container_s13006 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s13007
  %position_s13008 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %inserted_s13009 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1783
L1785:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1784
L1783:
  ; [turboada-runtime-legacy.ada:6124:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13006)
          to label %L1787 unwind label %L1786
L1787:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_28
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13010, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13010, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1789, label %L1788, !prof !1
L1788:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1785
L1789:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13010)
          to label %L1790 unwind label %L1786
L1790:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6125:9]
  ; VAR Node : ptr
  store ptr null, ptr %node_s13011  ; default null
  ; [turboada-runtime-legacy.ada:6127:11]
  ; CALL Add
  ; apply Add (procedure)
  %t40 = load {ptr, ptr}, ptr %key_s13007
  %t43 = load ptr, ptr %node_s13011
  store ptr %t43, ptr %t42  ; copy-in
  invoke void @sparrow__http__limits__bucket_maps__core__add_s3282710931(ptr %container_s13006, {ptr, ptr} %t40, ptr %t42, ptr %t45)
          to label %L1791 unwind label %L1786
L1791:
  %t46 = load ptr, ptr %t42  ; copy-out
  store ptr %t46, ptr %node_s13011  ; OUT param copy-back
  %t47 = load i8, ptr %t45  ; copy-out
  %t50 = sext i8 %t47 to i32
  %t51 = icmp sge i32 %t50, 0
  %t52 = icmp sle i32 %t50, 1
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L1793, label %L1792, !prof !1
L1792:
  %t54 = ptrtoint ptr @__exc.constraint_error to i64
  %t55 = inttoptr i64 %t54 to ptr
  store ptr %t55, ptr @__current_exception  ; bound check
  %t56 = load ptr, ptr @__pending_detail
  store ptr %t56, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1785
L1793:
  store i8 %t47, ptr %inserted_s13009  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:6128:11]
  ; ASSIGN Position :=
  %t59 = getelementptr i8, ptr %t58, i64 0  ; field
  ; apply Data (function)
  %t61 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13006)
          to label %L1794 unwind label %L1786
L1794:
  store ptr %t61, ptr %t59
  %t62 = getelementptr i8, ptr %t58, i64 8  ; field
  %t63 = load ptr, ptr %node_s13011
  store ptr %t63, ptr %t62
  call void @llvm.memmove.p0.p0.i64(ptr %position_s13008, ptr %t58, i64 16, i1 false)
  br label %L1795
L1786:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L1785
L1784:
  %t66 = call i64 @__ada_current_exception()
  %t67 = load ptr, ptr @__reported_detail
  %t68 = call ptr @__ada_master_current()
  store ptr %t68, ptr %t69
  br label %L1796
L1798:
  %t70 = load ptr, ptr %t69
  call void @__ada_master_unwind(ptr %t70)
  br label %L1797
L1796:
  br label %L1800
L1800:
  %t71 = load i32, ptr %t5
  switch i32 %t71, label %L1801 [ i32 1, label %L1802 ]
L1802:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13010)
          to label %L1803 unwind label %L1799
L1803:
  br label %L1800
L1799:
  %t74 = landingpad { ptr, i32 }
          cleanup
  br label %L1798
L1797:
  store i8 1, ptr @__finalize_failed
  br label %L1800
L1801:
  %t75 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L1804, label %L1805, !prof !0
L1804:
  br label %L1806
L1806:
  %t77 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t77)  ; a Finalize propagated an exception
  unreachable
L1805:
  store ptr %t67, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t66)  ; propagates after finalization
  unreachable
L1795:
  %t78 = call ptr @__ada_master_current()
  store ptr %t78, ptr %t79
  br label %L1807
L1809:
  %t80 = load ptr, ptr %t79
  call void @__ada_master_unwind(ptr %t80)
  br label %L1808
L1807:
  br label %L1811
L1811:
  %t81 = load i32, ptr %t5
  switch i32 %t81, label %L1812 [ i32 1, label %L1813 ]
L1813:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13010)
          to label %L1814 unwind label %L1810
L1814:
  br label %L1811
L1810:
  %t84 = landingpad { ptr, i32 }
          cleanup
  br label %L1809
L1808:
  store i8 1, ptr @__finalize_failed
  br label %L1811
L1812:
  %t85 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L1815, label %L1816, !prof !0
L1815:
  br label %L1806  ; a Finalize propagated an exception
L1816:
  ret void
}


; ============================================================
; PROCEDURE Insert
  ; [turboada-runtime-legacy.ada:6130:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__insert_s2572138968(ptr nonnull noalias dereferenceable(16) %p0, {ptr, ptr} %p1, ptr nonnull readonly dereferenceable(16) %p2) {
entry:
  %key_s13013 = alloca {ptr, ptr}
  %position_s13015 = alloca [16 x i8], align 8  ; record type
  %inserted_s13016 = alloca i8, align 4
  %t14 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1818, label %L1817, !prof !1  ; stack extent probe
L1817:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1818
L1818:
  %container_s13012 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s13013
  %new_item_s13014 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6131:9]
  ; VAR Position : ptr
  %t5 = getelementptr i8, ptr %position_s13015, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 16, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %position_s13015, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; Data
  store ptr null, ptr %t7  ; access default = null
  %t8 = getelementptr i8, ptr %t6, i64 8  ; Node
  store ptr null, ptr %t8  ; access default = null
  ; [turboada-runtime-legacy.ada:6132:9]
  ; VAR Inserted : i8
  ; [turboada-runtime-legacy.ada:6134:11]
  ; CALL Insert
  ; apply Insert (procedure)
  %t10 = load {ptr, ptr}, ptr %key_s13013
  call void @sparrow__http__limits__bucket_maps__core__insert_s3672091099(ptr %container_s13012, {ptr, ptr} %t10, ptr %new_item_s13014, ptr %position_s13015, ptr %t14)
  %t15 = load i8, ptr %t14  ; copy-out
  %t18 = sext i8 %t15 to i32
  %t19 = icmp sge i32 %t18, 0
  %t20 = icmp sle i32 %t18, 1
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L1820, label %L1819, !prof !1
L1819:
  br label %L1821
L1821:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; bound check
  unreachable
L1820:
  store i8 %t15, ptr %inserted_s13016  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:6135:11]
  ; IF statement
  ; -- evaluate condition
  %t23 = load i8, ptr %inserted_s13016
  %t25 = icmp ne i8 %t23, 0
  %t26 = xor i1 %t25, 1
  %t24 = zext i1 %t26 to i8
  %t27 = icmp ne i8 %t24, 0
  br i1 %t27, label %L1823, label %L1824  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1823:
  ; [turboada-runtime-legacy.ada:6135:32]
  ; RAISE constraint_error
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; raise statement
  unreachable
L1824:
  br label %L1822
  ; -- END IF
L1822:
  ret void
}


; ============================================================
; PROCEDURE Include
  ; [turboada-runtime-legacy.ada:6137:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__include_s2572138968(ptr nonnull noalias dereferenceable(16) %p0, {ptr, ptr} %p1, ptr nonnull readonly dereferenceable(16) %p2) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s13018 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_29
  %t13 = load i64, ptr @__rt_cbnd_29
  store i64 %t13, ptr %t12
  %held_s13020 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %node_s13021 = alloca ptr, align 8
  %added_s13022 = alloca i8, align 4
  %t42 = alloca ptr  ; copy-in/copy-out temp
  %t45 = alloca i8  ; copy-in/copy-out temp
  %t78 = alloca ptr
  %t88 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1826, label %L1825, !prof !1  ; stack extent probe
L1825:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1826
L1826:
  %container_s13017 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s13018
  %new_item_s13019 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1827
L1829:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1828
L1827:
  ; [turboada-runtime-legacy.ada:6138:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13017)
          to label %L1831 unwind label %L1830
L1831:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_29
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13020, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13020, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1833, label %L1832, !prof !1
L1832:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1829
L1833:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13020)
          to label %L1834 unwind label %L1830
L1834:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6139:9]
  ; VAR Node : ptr
  store ptr null, ptr %node_s13021  ; default null
  ; [turboada-runtime-legacy.ada:6140:9]
  ; VAR Added : i8
  ; [turboada-runtime-legacy.ada:6142:11]
  ; CALL Add
  ; apply Add (procedure)
  %t40 = load {ptr, ptr}, ptr %key_s13018
  %t43 = load ptr, ptr %node_s13021
  store ptr %t43, ptr %t42  ; copy-in
  invoke void @sparrow__http__limits__bucket_maps__core__add_s3282710931(ptr %container_s13017, {ptr, ptr} %t40, ptr %t42, ptr %t45)
          to label %L1835 unwind label %L1830
L1835:
  %t46 = load ptr, ptr %t42  ; copy-out
  store ptr %t46, ptr %node_s13021  ; OUT param copy-back
  %t47 = load i8, ptr %t45  ; copy-out
  %t50 = sext i8 %t47 to i32
  %t51 = icmp sge i32 %t50, 0
  %t52 = icmp sle i32 %t50, 1
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L1837, label %L1836, !prof !1
L1836:
  %t54 = ptrtoint ptr @__exc.constraint_error to i64
  %t55 = inttoptr i64 %t54 to ptr
  store ptr %t55, ptr @__current_exception  ; bound check
  %t56 = load ptr, ptr @__pending_detail
  store ptr %t56, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1829
L1837:
  store i8 %t47, ptr %added_s13022  ; OUT param copy-back
  ; [turboada-runtime-legacy.ada:6143:11]
  ; IF statement
  ; -- evaluate condition
  %t57 = load i8, ptr %added_s13022
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L1839, label %L1840  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1839:
  ; [turboada-runtime-legacy.ada:6144:13]
  ; ASSIGN .Element :=
  %t59 = load ptr, ptr %node_s13021
  %t60 = icmp eq ptr %t59, null
  br i1 %t60, label %L1841, label %L1842, !prof !0
L1841:
  %t61 = ptrtoint ptr @__exc.constraint_error to i64
  %t62 = inttoptr i64 %t61 to ptr
  store ptr %t62, ptr @__current_exception  ; access check (null dereference)
  %t63 = load ptr, ptr @__pending_detail
  store ptr %t63, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1829
L1842:
  %t64 = getelementptr i8, ptr %t59, i64 12  ; field
  %t65 = getelementptr i8, ptr %t64, i64 16  ; field
  ; apply Store (function)
  %t67 = invoke ptr @sparrow__http__limits__bucket_maps__elements__store_s4130521261(ptr %new_item_s13019)
          to label %L1843 unwind label %L1830
L1843:
  store ptr %t67, ptr %t65  ; assignment
  br label %L1838
L1840:
  ; -- ELSE branch
  ; [turboada-runtime-legacy.ada:6146:13]
  ; CALL Check_Elements
  ; apply Check_Elements (procedure)
  ; apply Counts (function)
  ; apply Data (function)
  %t69 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13017)
          to label %L1844 unwind label %L1830
L1844:
  %t70 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t69)
          to label %L1845 unwind label %L1830
L1845:
  invoke void @ada__containers__balanced_trees__check_elements_s4070302389(ptr %t70)
          to label %L1846 unwind label %L1830
L1846:
  ; [turboada-runtime-legacy.ada:6147:13]
  ; CALL Put
  ; apply Put (procedure)
  %t71 = load ptr, ptr %node_s13021
  %t72 = load {ptr, ptr}, ptr %key_s13018
  invoke void @sparrow__http__limits__bucket_maps__core__put_s2397402565(ptr %t71, {ptr, ptr} %t72, ptr %new_item_s13019)
          to label %L1847 unwind label %L1830
L1847:
  br label %L1838
  ; -- END IF
L1838:
  br label %L1848
L1830:
  %t74 = landingpad { ptr, i32 }
          cleanup
  br label %L1829
L1828:
  %t75 = call i64 @__ada_current_exception()
  %t76 = load ptr, ptr @__reported_detail
  %t77 = call ptr @__ada_master_current()
  store ptr %t77, ptr %t78
  br label %L1849
L1851:
  %t79 = load ptr, ptr %t78
  call void @__ada_master_unwind(ptr %t79)
  br label %L1850
L1849:
  br label %L1853
L1853:
  %t80 = load i32, ptr %t5
  switch i32 %t80, label %L1854 [ i32 1, label %L1855 ]
L1855:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13020)
          to label %L1856 unwind label %L1852
L1856:
  br label %L1853
L1852:
  %t83 = landingpad { ptr, i32 }
          cleanup
  br label %L1851
L1850:
  store i8 1, ptr @__finalize_failed
  br label %L1853
L1854:
  %t84 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t85 = icmp ne i8 %t84, 0
  br i1 %t85, label %L1857, label %L1858, !prof !0
L1857:
  br label %L1859
L1859:
  %t86 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t86)  ; a Finalize propagated an exception
  unreachable
L1858:
  store ptr %t76, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t75)  ; propagates after finalization
  unreachable
L1848:
  %t87 = call ptr @__ada_master_current()
  store ptr %t87, ptr %t88
  br label %L1860
L1862:
  %t89 = load ptr, ptr %t88
  call void @__ada_master_unwind(ptr %t89)
  br label %L1861
L1860:
  br label %L1864
L1864:
  %t90 = load i32, ptr %t5
  switch i32 %t90, label %L1865 [ i32 1, label %L1866 ]
L1866:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13020)
          to label %L1867 unwind label %L1863
L1867:
  br label %L1864
L1863:
  %t93 = landingpad { ptr, i32 }
          cleanup
  br label %L1862
L1861:
  store i8 1, ptr @__finalize_failed
  br label %L1864
L1865:
  %t94 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L1868, label %L1869, !prof !0
L1868:
  br label %L1859  ; a Finalize propagated an exception
L1869:
  ret void
}


; ============================================================
; PROCEDURE Replace
  ; [turboada-runtime-legacy.ada:6150:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__replace_s2572138968(ptr nonnull noalias dereferenceable(16) %p0, {ptr, ptr} %p1, ptr nonnull readonly dereferenceable(16) %p2) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s13024 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_30
  %t13 = load i64, ptr @__rt_cbnd_30
  store i64 %t13, ptr %t12
  %held_s13026 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %node_s13027 = alloca ptr, align 8
  %t52 = alloca ptr
  %t62 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1871, label %L1870, !prof !1  ; stack extent probe
L1870:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1871
L1871:
  %container_s13023 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s13024
  %new_item_s13025 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1872
L1874:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1873
L1872:
  ; [turboada-runtime-legacy.ada:6151:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13023)
          to label %L1876 unwind label %L1875
L1876:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_30
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13026, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13026, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1878, label %L1877, !prof !1
L1877:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1874
L1878:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13026)
          to label %L1879 unwind label %L1875
L1879:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6152:9]
  ; CONST Node : ptr
  ; apply Found (function)
  %t40 = load {ptr, ptr}, ptr %key_s13024
  %t41 = invoke ptr @sparrow__http__limits__bucket_maps__core__found_s3361585900(ptr %container_s13023, {ptr, ptr} %t40)
          to label %L1880 unwind label %L1875
L1880:
  store ptr %t41, ptr %node_s13027
  ; [turboada-runtime-legacy.ada:6154:11]
  ; CALL Check_Elements
  ; apply Check_Elements (procedure)
  ; apply Counts (function)
  ; apply Data (function)
  %t43 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13023)
          to label %L1881 unwind label %L1875
L1881:
  %t44 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t43)
          to label %L1882 unwind label %L1875
L1882:
  invoke void @ada__containers__balanced_trees__check_elements_s4070302389(ptr %t44)
          to label %L1883 unwind label %L1875
L1883:
  ; [turboada-runtime-legacy.ada:6155:11]
  ; CALL Put
  ; apply Put (procedure)
  %t45 = load ptr, ptr %node_s13027
  %t46 = load {ptr, ptr}, ptr %key_s13024
  invoke void @sparrow__http__limits__bucket_maps__core__put_s2397402565(ptr %t45, {ptr, ptr} %t46, ptr %new_item_s13025)
          to label %L1884 unwind label %L1875
L1884:
  br label %L1885
L1875:
  %t48 = landingpad { ptr, i32 }
          cleanup
  br label %L1874
L1873:
  %t49 = call i64 @__ada_current_exception()
  %t50 = load ptr, ptr @__reported_detail
  %t51 = call ptr @__ada_master_current()
  store ptr %t51, ptr %t52
  br label %L1886
L1888:
  %t53 = load ptr, ptr %t52
  call void @__ada_master_unwind(ptr %t53)
  br label %L1887
L1886:
  br label %L1890
L1890:
  %t54 = load i32, ptr %t5
  switch i32 %t54, label %L1891 [ i32 1, label %L1892 ]
L1892:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13026)
          to label %L1893 unwind label %L1889
L1893:
  br label %L1890
L1889:
  %t57 = landingpad { ptr, i32 }
          cleanup
  br label %L1888
L1887:
  store i8 1, ptr @__finalize_failed
  br label %L1890
L1891:
  %t58 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t59 = icmp ne i8 %t58, 0
  br i1 %t59, label %L1894, label %L1895, !prof !0
L1894:
  br label %L1896
L1896:
  %t60 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t60)  ; a Finalize propagated an exception
  unreachable
L1895:
  store ptr %t50, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t49)  ; propagates after finalization
  unreachable
L1885:
  %t61 = call ptr @__ada_master_current()
  store ptr %t61, ptr %t62
  br label %L1897
L1899:
  %t63 = load ptr, ptr %t62
  call void @__ada_master_unwind(ptr %t63)
  br label %L1898
L1897:
  br label %L1901
L1901:
  %t64 = load i32, ptr %t5
  switch i32 %t64, label %L1902 [ i32 1, label %L1903 ]
L1903:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13026)
          to label %L1904 unwind label %L1900
L1904:
  br label %L1901
L1900:
  %t67 = landingpad { ptr, i32 }
          cleanup
  br label %L1899
L1898:
  store i8 1, ptr @__finalize_failed
  br label %L1901
L1902:
  %t68 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L1905, label %L1906, !prof !0
L1905:
  br label %L1896  ; a Finalize propagated an exception
L1906:
  ret void
}


; ============================================================
; PROCEDURE Exclude
  ; [turboada-runtime-legacy.ada:6157:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__exclude_s2982290019(ptr nonnull noalias dereferenceable(16) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s13029 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_31
  %t13 = load i64, ptr @__rt_cbnd_31
  store i64 %t13, ptr %t12
  %held_s13030 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t49 = alloca ptr
  %t59 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1908, label %L1907, !prof !1  ; stack extent probe
L1907:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1908
L1908:
  %container_s13028 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s13029
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1909
L1911:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1910
L1909:
  ; [turboada-runtime-legacy.ada:6157:69]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13028)
          to label %L1913 unwind label %L1912
L1913:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_31
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13030, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13030, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1915, label %L1914, !prof !1
L1914:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1911
L1915:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13030)
          to label %L1916 unwind label %L1912
L1916:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6157:121]
  ; CALL Remove
  ; apply Remove (procedure)
  ; apply Data (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13028)
          to label %L1917 unwind label %L1912
L1917:
  ; apply Find (function)
  ; apply Data (function)
  %t42 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13028)
          to label %L1918 unwind label %L1912
L1918:
  %t43 = load {ptr, ptr}, ptr %key_s13029
  %t44 = invoke ptr @sparrow__http__limits__bucket_maps__core__search__find_s2705207128(ptr %t42, {ptr, ptr} %t43)
          to label %L1919 unwind label %L1912
L1919:
  invoke void @sparrow__http__limits__bucket_maps__core__table__remove_s3217539546(ptr %t40, ptr %t44)
          to label %L1920 unwind label %L1912
L1920:
  br label %L1921
L1912:
  %t45 = landingpad { ptr, i32 }
          cleanup
  br label %L1911
L1910:
  %t46 = call i64 @__ada_current_exception()
  %t47 = load ptr, ptr @__reported_detail
  %t48 = call ptr @__ada_master_current()
  store ptr %t48, ptr %t49
  br label %L1922
L1924:
  %t50 = load ptr, ptr %t49
  call void @__ada_master_unwind(ptr %t50)
  br label %L1923
L1922:
  br label %L1926
L1926:
  %t51 = load i32, ptr %t5
  switch i32 %t51, label %L1927 [ i32 1, label %L1928 ]
L1928:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13030)
          to label %L1929 unwind label %L1925
L1929:
  br label %L1926
L1925:
  %t54 = landingpad { ptr, i32 }
          cleanup
  br label %L1924
L1923:
  store i8 1, ptr @__finalize_failed
  br label %L1926
L1927:
  %t55 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t56 = icmp ne i8 %t55, 0
  br i1 %t56, label %L1930, label %L1931, !prof !0
L1930:
  br label %L1932
L1932:
  %t57 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t57)  ; a Finalize propagated an exception
  unreachable
L1931:
  store ptr %t47, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t46)  ; propagates after finalization
  unreachable
L1921:
  %t58 = call ptr @__ada_master_current()
  store ptr %t58, ptr %t59
  br label %L1933
L1935:
  %t60 = load ptr, ptr %t59
  call void @__ada_master_unwind(ptr %t60)
  br label %L1934
L1933:
  br label %L1937
L1937:
  %t61 = load i32, ptr %t5
  switch i32 %t61, label %L1938 [ i32 1, label %L1939 ]
L1939:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13030)
          to label %L1940 unwind label %L1936
L1940:
  br label %L1937
L1936:
  %t64 = landingpad { ptr, i32 }
          cleanup
  br label %L1935
L1934:
  store i8 1, ptr @__finalize_failed
  br label %L1937
L1938:
  %t65 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L1941, label %L1942, !prof !0
L1941:
  br label %L1932  ; a Finalize propagated an exception
L1942:
  ret void
}


; ============================================================
; PROCEDURE Delete
  ; [turboada-runtime-legacy.ada:6158:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__delete_s2982290019(ptr nonnull noalias dereferenceable(16) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s13032 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_32
  %t13 = load i64, ptr @__rt_cbnd_32
  store i64 %t13, ptr %t12
  %held_s13033 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t48 = alloca ptr
  %t58 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1944, label %L1943, !prof !1  ; stack extent probe
L1943:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1944
L1944:
  %container_s13031 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s13032
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1945
L1947:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1946
L1945:
  ; [turboada-runtime-legacy.ada:6158:68]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13031)
          to label %L1949 unwind label %L1948
L1949:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_32
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13033, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13033, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1951, label %L1950, !prof !1
L1950:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1947
L1951:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13033)
          to label %L1952 unwind label %L1948
L1952:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6158:120]
  ; CALL Remove
  ; apply Remove (procedure)
  ; apply Data (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13031)
          to label %L1953 unwind label %L1948
L1953:
  ; apply Found (function)
  %t42 = load {ptr, ptr}, ptr %key_s13032
  %t43 = invoke ptr @sparrow__http__limits__bucket_maps__core__found_s3361585900(ptr %container_s13031, {ptr, ptr} %t42)
          to label %L1954 unwind label %L1948
L1954:
  invoke void @sparrow__http__limits__bucket_maps__core__table__remove_s3217539546(ptr %t40, ptr %t43)
          to label %L1955 unwind label %L1948
L1955:
  br label %L1956
L1948:
  %t44 = landingpad { ptr, i32 }
          cleanup
  br label %L1947
L1946:
  %t45 = call i64 @__ada_current_exception()
  %t46 = load ptr, ptr @__reported_detail
  %t47 = call ptr @__ada_master_current()
  store ptr %t47, ptr %t48
  br label %L1957
L1959:
  %t49 = load ptr, ptr %t48
  call void @__ada_master_unwind(ptr %t49)
  br label %L1958
L1957:
  br label %L1961
L1961:
  %t50 = load i32, ptr %t5
  switch i32 %t50, label %L1962 [ i32 1, label %L1963 ]
L1963:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13033)
          to label %L1964 unwind label %L1960
L1964:
  br label %L1961
L1960:
  %t53 = landingpad { ptr, i32 }
          cleanup
  br label %L1959
L1958:
  store i8 1, ptr @__finalize_failed
  br label %L1961
L1962:
  %t54 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L1965, label %L1966, !prof !0
L1965:
  br label %L1967
L1967:
  %t56 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t56)  ; a Finalize propagated an exception
  unreachable
L1966:
  store ptr %t46, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t45)  ; propagates after finalization
  unreachable
L1956:
  %t57 = call ptr @__ada_master_current()
  store ptr %t57, ptr %t58
  br label %L1968
L1970:
  %t59 = load ptr, ptr %t58
  call void @__ada_master_unwind(ptr %t59)
  br label %L1969
L1968:
  br label %L1972
L1972:
  %t60 = load i32, ptr %t5
  switch i32 %t60, label %L1973 [ i32 1, label %L1974 ]
L1974:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13033)
          to label %L1975 unwind label %L1971
L1975:
  br label %L1972
L1971:
  %t63 = landingpad { ptr, i32 }
          cleanup
  br label %L1970
L1969:
  store i8 1, ptr @__finalize_failed
  br label %L1972
L1973:
  %t64 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L1976, label %L1977, !prof !0
L1976:
  br label %L1967  ; a Finalize propagated an exception
L1977:
  ret void
}


; ============================================================
; PROCEDURE Delete
  ; [turboada-runtime-legacy.ada:6159:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__delete_s3222681567(ptr nonnull noalias dereferenceable(16) %p0, ptr nonnull noalias dereferenceable(16) %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_33
  %t13 = load i64, ptr @__rt_cbnd_33
  store i64 %t13, ptr %t12
  %held_s13036 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t51 = alloca ptr
  %t61 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1979, label %L1978, !prof !1  ; stack extent probe
L1978:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1979
L1979:
  %container_s13034 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s13035 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1980
L1982:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1981
L1980:
  ; [turboada-runtime-legacy.ada:6160:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13034)
          to label %L1984 unwind label %L1983
L1984:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_33
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13036, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13036, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 0 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1986, label %L1985, !prof !1
L1985:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1982
L1986:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 0, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13036)
          to label %L1987 unwind label %L1983
L1987:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6162:11]
  ; CALL Remove
  ; apply Remove (procedure)
  ; apply Data (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13034)
          to label %L1988 unwind label %L1983
L1988:
  ; apply Checked (function)
  %t43 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s2447459780(ptr %container_s13034, ptr %position_s13035)
          to label %L1989 unwind label %L1983
L1989:
  invoke void @sparrow__http__limits__bucket_maps__core__table__remove_s3217539546(ptr %t40, ptr %t43)
          to label %L1990 unwind label %L1983
L1990:
  ; [turboada-runtime-legacy.ada:6163:11]
  ; ASSIGN Position :=
  call void @llvm.memmove.p0.p0.i64(ptr %position_s13035, ptr @sparrow__http__limits__bucket_maps__core__no_element, i64 16, i1 false)
  br label %L1991
L1983:
  %t47 = landingpad { ptr, i32 }
          cleanup
  br label %L1982
L1981:
  %t48 = call i64 @__ada_current_exception()
  %t49 = load ptr, ptr @__reported_detail
  %t50 = call ptr @__ada_master_current()
  store ptr %t50, ptr %t51
  br label %L1992
L1994:
  %t52 = load ptr, ptr %t51
  call void @__ada_master_unwind(ptr %t52)
  br label %L1993
L1992:
  br label %L1996
L1996:
  %t53 = load i32, ptr %t5
  switch i32 %t53, label %L1997 [ i32 1, label %L1998 ]
L1998:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13036)
          to label %L1999 unwind label %L1995
L1999:
  br label %L1996
L1995:
  %t56 = landingpad { ptr, i32 }
          cleanup
  br label %L1994
L1993:
  store i8 1, ptr @__finalize_failed
  br label %L1996
L1997:
  %t57 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L2000, label %L2001, !prof !0
L2000:
  br label %L2002
L2002:
  %t59 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t59)  ; a Finalize propagated an exception
  unreachable
L2001:
  store ptr %t49, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t48)  ; propagates after finalization
  unreachable
L1991:
  %t60 = call ptr @__ada_master_current()
  store ptr %t60, ptr %t61
  br label %L2003
L2005:
  %t62 = load ptr, ptr %t61
  call void @__ada_master_unwind(ptr %t62)
  br label %L2004
L2003:
  br label %L2007
L2007:
  %t63 = load i32, ptr %t5
  switch i32 %t63, label %L2008 [ i32 1, label %L2009 ]
L2009:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13036)
          to label %L2010 unwind label %L2006
L2010:
  br label %L2007
L2006:
  %t66 = landingpad { ptr, i32 }
          cleanup
  br label %L2005
L2004:
  store i8 1, ptr @__finalize_failed
  br label %L2007
L2008:
  %t67 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L2011, label %L2012, !prof !0
L2011:
  br label %L2002  ; a Finalize propagated an exception
L2012:
  ret void
}


; ============================================================
; FUNCTION First
  ; [turboada-runtime-legacy.ada:6165:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__core__first_s2611233269(ptr nonnull readonly dereferenceable(16) %p0) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_34
  %t13 = load i64, ptr @__rt_cbnd_34
  store i64 %t13, ptr %t12
  %held_s13038 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t46 = alloca i128, align 8  ; the result came back as a value
  %t51 = alloca ptr
  %t61 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2014, label %L2013, !prof !1  ; stack extent probe
L2013:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2014
L2014:
  %container_s13037 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6166:10]
  ; RETURN from First
  ; [turboada-runtime-legacy.ada:6166:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2015
L2017:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2016
L2015:
  ; [turboada-runtime-legacy.ada:6166:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13037)
          to label %L2019 unwind label %L2018
L2019:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_34
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13038, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13038, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L2021, label %L2020, !prof !1
L2020:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2017
L2021:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13038)
          to label %L2022 unwind label %L2018
L2022:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Make (function)
  ; apply Data (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13037)
          to label %L2023 unwind label %L2018
L2023:
  ; apply First (function)
  ; apply Data (function)
  %t42 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13037)
          to label %L2024 unwind label %L2018
L2024:
  %t43 = add i32 0, 0
  %t44 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__first_s3502384298(ptr %t42, i32 %t43)
          to label %L2025 unwind label %L2018
L2025:
  %t45 = invoke i128 @sparrow__http__limits__bucket_maps__core__make_s2717467466(ptr %t40, ptr %t44)
          to label %L2026 unwind label %L2018
L2026:
  store i128 %t45, ptr %t46, align 8
  br label %L2027
L2018:
  %t47 = landingpad { ptr, i32 }
          cleanup
  br label %L2017
L2016:
  %t48 = call i64 @__ada_current_exception()
  %t49 = load ptr, ptr @__reported_detail
  %t50 = call ptr @__ada_master_current()
  store ptr %t50, ptr %t51
  br label %L2028
L2030:
  %t52 = load ptr, ptr %t51
  call void @__ada_master_unwind(ptr %t52)
  br label %L2029
L2028:
  br label %L2032
L2032:
  %t53 = load i32, ptr %t5
  switch i32 %t53, label %L2033 [ i32 1, label %L2034 ]
L2034:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13038)
          to label %L2035 unwind label %L2031
L2035:
  br label %L2032
L2031:
  %t56 = landingpad { ptr, i32 }
          cleanup
  br label %L2030
L2029:
  store i8 1, ptr @__finalize_failed
  br label %L2032
L2033:
  %t57 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L2036, label %L2037, !prof !0
L2036:
  br label %L2038
L2038:
  %t59 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t59)  ; a Finalize propagated an exception
  unreachable
L2037:
  store ptr %t49, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t48)  ; propagates after finalization
  unreachable
L2027:
  %t60 = call ptr @__ada_master_current()
  store ptr %t60, ptr %t61
  br label %L2039
L2041:
  %t62 = load ptr, ptr %t61
  call void @__ada_master_unwind(ptr %t62)
  br label %L2040
L2039:
  br label %L2043
L2043:
  %t63 = load i32, ptr %t5
  switch i32 %t63, label %L2044 [ i32 1, label %L2045 ]
L2045:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13038)
          to label %L2046 unwind label %L2042
L2046:
  br label %L2043
L2042:
  %t66 = landingpad { ptr, i32 }
          cleanup
  br label %L2041
L2040:
  store i8 1, ptr @__finalize_failed
  br label %L2043
L2044:
  %t67 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L2047, label %L2048, !prof !0
L2047:
  br label %L2038  ; a Finalize propagated an exception
L2048:
  %t69 = load i128, ptr %t46, align 1  ; the result travels in registers
  ret i128 %t69
}


; ============================================================
; FUNCTION Next
  ; [turboada-runtime-legacy.ada:6167:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__core__next_s3801477537(ptr nonnull readonly dereferenceable(16) %p0) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_35
  %t13 = load i64, ptr @__rt_cbnd_35
  store i64 %t13, ptr %t12
  %held_s13040 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t58 = alloca i128, align 8  ; the result came back as a value
  %t64 = alloca ptr
  %t74 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2050, label %L2049, !prof !1  ; stack extent probe
L2049:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2050
L2050:
  %position_s13039 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6168:10]
  ; RETURN from Next
  ; [turboada-runtime-legacy.ada:6168:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2051
L2053:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2052
L2051:
  ; [turboada-runtime-legacy.ada:6168:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3919971034(ptr %position_s13039)
          to label %L2055 unwind label %L2054
L2055:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_35
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13040, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13040, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L2057, label %L2056, !prof !1
L2056:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2053
L2057:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13040)
          to label %L2058 unwind label %L2054
L2058:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; [turboada-runtime-legacy.ada:6169:17]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t40 = getelementptr i8, ptr %position_s13039, i64 8  ; field
  %t41 = load ptr, ptr %t40  ; .Node
  %t42 = inttoptr i64 0 to ptr
  %t43 = icmp eq ptr %t41, %t42
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br i1 %t45, label %L2060, label %L2061  ; IF expression condition
L2060:
  br label %L2062
L2062:
  br label %L2059
L2061:
  ; apply Make (function)
  %t48 = getelementptr i8, ptr %position_s13039, i64 0  ; field
  %t49 = load ptr, ptr %t48  ; .Data
  ; apply Next (function)
  %t51 = getelementptr i8, ptr %position_s13039, i64 0  ; field
  %t52 = load ptr, ptr %t51  ; .Data
  %t54 = getelementptr i8, ptr %position_s13039, i64 8  ; field
  %t55 = load ptr, ptr %t54  ; .Node
  %t56 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__next_s4241558549(ptr %t52, ptr %t55)
          to label %L2063 unwind label %L2054
L2063:
  %t57 = invoke i128 @sparrow__http__limits__bucket_maps__core__make_s2717467466(ptr %t49, ptr %t56)
          to label %L2064 unwind label %L2054
L2064:
  store i128 %t57, ptr %t58, align 8
  br label %L2065
L2065:
  br label %L2059
L2059:
  %t59 = phi ptr [ @sparrow__http__limits__bucket_maps__core__no_element, %L2062 ], [ %t58, %L2065 ]
  br label %L2066
L2054:
  %t60 = landingpad { ptr, i32 }
          cleanup
  br label %L2053
L2052:
  %t61 = call i64 @__ada_current_exception()
  %t62 = load ptr, ptr @__reported_detail
  %t63 = call ptr @__ada_master_current()
  store ptr %t63, ptr %t64
  br label %L2067
L2069:
  %t65 = load ptr, ptr %t64
  call void @__ada_master_unwind(ptr %t65)
  br label %L2068
L2067:
  br label %L2071
L2071:
  %t66 = load i32, ptr %t5
  switch i32 %t66, label %L2072 [ i32 1, label %L2073 ]
L2073:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13040)
          to label %L2074 unwind label %L2070
L2074:
  br label %L2071
L2070:
  %t69 = landingpad { ptr, i32 }
          cleanup
  br label %L2069
L2068:
  store i8 1, ptr @__finalize_failed
  br label %L2071
L2072:
  %t70 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t71 = icmp ne i8 %t70, 0
  br i1 %t71, label %L2075, label %L2076, !prof !0
L2075:
  br label %L2077
L2077:
  %t72 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t72)  ; a Finalize propagated an exception
  unreachable
L2076:
  store ptr %t62, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t61)  ; propagates after finalization
  unreachable
L2066:
  %t73 = call ptr @__ada_master_current()
  store ptr %t73, ptr %t74
  br label %L2078
L2080:
  %t75 = load ptr, ptr %t74
  call void @__ada_master_unwind(ptr %t75)
  br label %L2079
L2078:
  br label %L2082
L2082:
  %t76 = load i32, ptr %t5
  switch i32 %t76, label %L2083 [ i32 1, label %L2084 ]
L2084:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13040)
          to label %L2085 unwind label %L2081
L2085:
  br label %L2082
L2081:
  %t79 = landingpad { ptr, i32 }
          cleanup
  br label %L2080
L2079:
  store i8 1, ptr @__finalize_failed
  br label %L2082
L2083:
  %t80 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t81 = icmp ne i8 %t80, 0
  br i1 %t81, label %L2086, label %L2087, !prof !0
L2086:
  br label %L2077  ; a Finalize propagated an exception
L2087:
  %t82 = load i128, ptr %t59, align 1  ; the result travels in registers
  ret i128 %t82
}


; ============================================================
; PROCEDURE Next
  ; [turboada-runtime-legacy.ada:6170:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__next_s3569651353(ptr nonnull noalias dereferenceable(16) %p0) {
entry:
  %t8 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2089, label %L2088, !prof !1  ; stack extent probe
L2088:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2089
L2089:
  %position_s13041 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6170:58]
  ; ASSIGN Position :=
  ; apply Next (function)
  %t7 = call i128 @sparrow__http__limits__bucket_maps__core__next_s3801477537(ptr %position_s13041)
  store i128 %t7, ptr %t8, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %position_s13041, ptr %t8, i64 16, i1 false)
  ret void
}


; ============================================================
; FUNCTION Next
  ; [turboada-runtime-legacy.ada:6171:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__core__next_s3815112497(ptr nonnull readonly dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1) inlinehint {
entry:
  %t27 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2091, label %L2090, !prof !1  ; stack extent probe
L2090:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2091
L2091:
  %container_s13042 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s13043 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6172:10]
  ; RETURN from Next
  ; [turboada-runtime-legacy.ada:6172:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %position_s13043, i64 8  ; field
  %t7 = load ptr, ptr %t6  ; .Node
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp ne ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check2095
Landthen_check2095:
  br i1 %t11, label %Landthen_right2093, label %Landthen_done2094
Landthen_right2093:
  %t13 = getelementptr i8, ptr %position_s13043, i64 0  ; field
  %t14 = load ptr, ptr %t13  ; .Data
  ; apply Data (function)
  %t16 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13042)
  %t17 = icmp ne ptr %t14, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_merge2096
Landthen_merge2096:
  br label %Landthen_done2094
Landthen_done2094:
  %t20 = phi i1 [ false, %Landthen_check2095 ], [ %t19, %Landthen_merge2096 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L2097, label %L2098  ; IF expression condition
L2097:
  ; [turboada-runtime-legacy.ada:6172:83]
  ; RAISE expression program_error
  %t23 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t23)  ; raise expression
  unreachable
L2099:
  %t24 = inttoptr i64 0 to ptr
  br label %L2100
L2100:
  br label %L2092
L2098:
  ; apply Next (function)
  %t26 = call i128 @sparrow__http__limits__bucket_maps__core__next_s3801477537(ptr %position_s13043)
  store i128 %t26, ptr %t27, align 8
  br label %L2101
L2101:
  br label %L2092
L2092:
  %t28 = phi ptr [ %t24, %L2100 ], [ %t27, %L2101 ]
  %t29 = load i128, ptr %t28, align 1  ; the result travels in registers
  ret i128 %t29
}


; ============================================================
; PROCEDURE Next
  ; [turboada-runtime-legacy.ada:6173:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__next_s3222681567(ptr nonnull readonly dereferenceable(16) %p0, ptr nonnull noalias dereferenceable(16) %p1) {
entry:
  %t9 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2103, label %L2102, !prof !1  ; stack extent probe
L2102:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2103
L2103:
  %container_s13044 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s13045 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6173:75]
  ; ASSIGN Position :=
  ; apply Next (function)
  %t8 = call i128 @sparrow__http__limits__bucket_maps__core__next_s3815112497(ptr %container_s13044, ptr %position_s13045)
  store i128 %t8, ptr %t9, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %position_s13045, ptr %t9, i64 16, i1 false)
  ret void
}


; ============================================================
; FUNCTION Find
  ; [turboada-runtime-legacy.ada:6174:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__core__find_s3978473897(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s13047 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_36
  %t13 = load i64, ptr @__rt_cbnd_36
  store i64 %t13, ptr %t12
  %held_s13048 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t46 = alloca i128, align 8  ; the result came back as a value
  %t51 = alloca ptr
  %t61 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2105, label %L2104, !prof !1  ; stack extent probe
L2104:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2105
L2105:
  %container_s13046 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s13047
  ; [turboada-runtime-legacy.ada:6175:10]
  ; RETURN from Find
  ; [turboada-runtime-legacy.ada:6175:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2106
L2108:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2107
L2106:
  ; [turboada-runtime-legacy.ada:6175:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13046)
          to label %L2110 unwind label %L2109
L2110:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_36
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13048, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13048, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L2112, label %L2111, !prof !1
L2111:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2108
L2112:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13048)
          to label %L2113 unwind label %L2109
L2113:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Make (function)
  ; apply Data (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13046)
          to label %L2114 unwind label %L2109
L2114:
  ; apply Find (function)
  ; apply Data (function)
  %t42 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13046)
          to label %L2115 unwind label %L2109
L2115:
  %t43 = load {ptr, ptr}, ptr %key_s13047
  %t44 = invoke ptr @sparrow__http__limits__bucket_maps__core__search__find_s2705207128(ptr %t42, {ptr, ptr} %t43)
          to label %L2116 unwind label %L2109
L2116:
  %t45 = invoke i128 @sparrow__http__limits__bucket_maps__core__make_s2717467466(ptr %t40, ptr %t44)
          to label %L2117 unwind label %L2109
L2117:
  store i128 %t45, ptr %t46, align 8
  br label %L2118
L2109:
  %t47 = landingpad { ptr, i32 }
          cleanup
  br label %L2108
L2107:
  %t48 = call i64 @__ada_current_exception()
  %t49 = load ptr, ptr @__reported_detail
  %t50 = call ptr @__ada_master_current()
  store ptr %t50, ptr %t51
  br label %L2119
L2121:
  %t52 = load ptr, ptr %t51
  call void @__ada_master_unwind(ptr %t52)
  br label %L2120
L2119:
  br label %L2123
L2123:
  %t53 = load i32, ptr %t5
  switch i32 %t53, label %L2124 [ i32 1, label %L2125 ]
L2125:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13048)
          to label %L2126 unwind label %L2122
L2126:
  br label %L2123
L2122:
  %t56 = landingpad { ptr, i32 }
          cleanup
  br label %L2121
L2120:
  store i8 1, ptr @__finalize_failed
  br label %L2123
L2124:
  %t57 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L2127, label %L2128, !prof !0
L2127:
  br label %L2129
L2129:
  %t59 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t59)  ; a Finalize propagated an exception
  unreachable
L2128:
  store ptr %t49, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t48)  ; propagates after finalization
  unreachable
L2118:
  %t60 = call ptr @__ada_master_current()
  store ptr %t60, ptr %t61
  br label %L2130
L2132:
  %t62 = load ptr, ptr %t61
  call void @__ada_master_unwind(ptr %t62)
  br label %L2131
L2130:
  br label %L2134
L2134:
  %t63 = load i32, ptr %t5
  switch i32 %t63, label %L2135 [ i32 1, label %L2136 ]
L2136:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13048)
          to label %L2137 unwind label %L2133
L2137:
  br label %L2134
L2133:
  %t66 = landingpad { ptr, i32 }
          cleanup
  br label %L2132
L2131:
  store i8 1, ptr @__finalize_failed
  br label %L2134
L2135:
  %t67 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L2138, label %L2139, !prof !0
L2138:
  br label %L2129  ; a Finalize propagated an exception
L2139:
  %t69 = load i128, ptr %t46, align 1  ; the result travels in registers
  ret i128 %t69
}


; ============================================================
; FUNCTION Element
  ; [turboada-runtime-legacy.ada:6176:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__core__element_s2752684920(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s13050 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_37
  %t13 = load i64, ptr @__rt_cbnd_37
  store i64 %t13, ptr %t12
  %held_s13051 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t64 = alloca i128, align 8  ; the result came back as a value
  %t69 = alloca ptr
  %t79 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2141, label %L2140, !prof !1  ; stack extent probe
L2140:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2141
L2141:
  %container_s13049 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s13050
  ; [turboada-runtime-legacy.ada:6177:10]
  ; RETURN from Element
  ; [turboada-runtime-legacy.ada:6177:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2142
L2144:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2143
L2142:
  ; [turboada-runtime-legacy.ada:6177:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13049)
          to label %L2146 unwind label %L2145
L2146:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_37
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13051, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13051, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L2148, label %L2147, !prof !1
L2147:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2144
L2148:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13051)
          to label %L2149 unwind label %L2145
L2149:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Fetch (function)
  ; apply Found (function)
  %t41 = load {ptr, ptr}, ptr %key_s13050
  %t42 = invoke ptr @sparrow__http__limits__bucket_maps__core__found_s3361585900(ptr %container_s13049, {ptr, ptr} %t41)
          to label %L2150 unwind label %L2145
L2150:
  %t43 = icmp eq ptr %t42, null
  br i1 %t43, label %L2151, label %L2152, !prof !0
L2151:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  %t45 = inttoptr i64 %t44 to ptr
  store ptr %t45, ptr @__current_exception  ; access check (null dereference)
  %t46 = load ptr, ptr @__pending_detail
  store ptr %t46, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2144
L2152:
  %t47 = getelementptr i8, ptr %t42, i64 12  ; field
  %t48 = getelementptr i8, ptr %t47, i64 16  ; field
  %t49 = load ptr, ptr %t48  ; .Element
  %t50 = icmp eq ptr %t49, null
  br i1 %t50, label %L2153, label %L2154, !prof !0
L2153:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; access-to-object attribute prefix is null
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2144
L2154:
  ; apply Found (function)
  %t55 = load {ptr, ptr}, ptr %key_s13050
  %t56 = invoke ptr @sparrow__http__limits__bucket_maps__core__found_s3361585900(ptr %container_s13049, {ptr, ptr} %t55)
          to label %L2155 unwind label %L2145
L2155:
  %t57 = icmp eq ptr %t56, null
  br i1 %t57, label %L2156, label %L2157, !prof !0
L2156:
  %t58 = ptrtoint ptr @__exc.constraint_error to i64
  %t59 = inttoptr i64 %t58 to ptr
  store ptr %t59, ptr @__current_exception  ; access check (null dereference)
  %t60 = load ptr, ptr @__pending_detail
  store ptr %t60, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2144
L2157:
  %t61 = getelementptr i8, ptr %t56, i64 12  ; field
  %t62 = getelementptr i8, ptr %t61, i64 16  ; field
  %t39 = getelementptr i8, ptr %t62, i64 0  ; 'Access
  %t63 = invoke i128 @sparrow__http__limits__bucket_maps__elements__policy__fetch_s2856180362(ptr %t39)
          to label %L2158 unwind label %L2145
L2158:
  store i128 %t63, ptr %t64, align 8
  br label %L2159
L2145:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L2144
L2143:
  %t66 = call i64 @__ada_current_exception()
  %t67 = load ptr, ptr @__reported_detail
  %t68 = call ptr @__ada_master_current()
  store ptr %t68, ptr %t69
  br label %L2160
L2162:
  %t70 = load ptr, ptr %t69
  call void @__ada_master_unwind(ptr %t70)
  br label %L2161
L2160:
  br label %L2164
L2164:
  %t71 = load i32, ptr %t5
  switch i32 %t71, label %L2165 [ i32 1, label %L2166 ]
L2166:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13051)
          to label %L2167 unwind label %L2163
L2167:
  br label %L2164
L2163:
  %t74 = landingpad { ptr, i32 }
          cleanup
  br label %L2162
L2161:
  store i8 1, ptr @__finalize_failed
  br label %L2164
L2165:
  %t75 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L2168, label %L2169, !prof !0
L2168:
  br label %L2170
L2170:
  %t77 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t77)  ; a Finalize propagated an exception
  unreachable
L2169:
  store ptr %t67, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t66)  ; propagates after finalization
  unreachable
L2159:
  %t78 = call ptr @__ada_master_current()
  store ptr %t78, ptr %t79
  br label %L2171
L2173:
  %t80 = load ptr, ptr %t79
  call void @__ada_master_unwind(ptr %t80)
  br label %L2172
L2171:
  br label %L2175
L2175:
  %t81 = load i32, ptr %t5
  switch i32 %t81, label %L2176 [ i32 1, label %L2177 ]
L2177:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13051)
          to label %L2178 unwind label %L2174
L2178:
  br label %L2175
L2174:
  %t84 = landingpad { ptr, i32 }
          cleanup
  br label %L2173
L2172:
  store i8 1, ptr @__finalize_failed
  br label %L2175
L2176:
  %t85 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L2179, label %L2180, !prof !0
L2179:
  br label %L2170  ; a Finalize propagated an exception
L2180:
  %t87 = load i128, ptr %t64, align 1  ; the result travels in registers
  ret i128 %t87
}


; ============================================================
; FUNCTION Contains
  ; [turboada-runtime-legacy.ada:6178:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__contains_s2757883444(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %key_s13053 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_38
  %t13 = load i64, ptr @__rt_cbnd_38
  store i64 %t13, ptr %t12
  %held_s13054 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t50 = alloca ptr
  %t60 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2182, label %L2181, !prof !1  ; stack extent probe
L2181:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2182
L2182:
  %container_s13052 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s13053
  ; [turboada-runtime-legacy.ada:6179:10]
  ; RETURN from Contains
  ; [turboada-runtime-legacy.ada:6179:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2183
L2185:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2184
L2183:
  ; [turboada-runtime-legacy.ada:6179:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13052)
          to label %L2187 unwind label %L2186
L2187:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_38
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13054, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13054, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L2189, label %L2188, !prof !1
L2188:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2185
L2189:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13054)
          to label %L2190 unwind label %L2186
L2190:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Find (function)
  ; apply Data (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13052)
          to label %L2191 unwind label %L2186
L2191:
  %t41 = load {ptr, ptr}, ptr %key_s13053
  %t42 = invoke ptr @sparrow__http__limits__bucket_maps__core__search__find_s2705207128(ptr %t40, {ptr, ptr} %t41)
          to label %L2192 unwind label %L2186
L2192:
  %t43 = inttoptr i64 0 to ptr
  %t44 = icmp ne ptr %t42, %t43
  %t45 = zext i1 %t44 to i8
  br label %L2193
L2186:
  %t46 = landingpad { ptr, i32 }
          cleanup
  br label %L2185
L2184:
  %t47 = call i64 @__ada_current_exception()
  %t48 = load ptr, ptr @__reported_detail
  %t49 = call ptr @__ada_master_current()
  store ptr %t49, ptr %t50
  br label %L2194
L2196:
  %t51 = load ptr, ptr %t50
  call void @__ada_master_unwind(ptr %t51)
  br label %L2195
L2194:
  br label %L2198
L2198:
  %t52 = load i32, ptr %t5
  switch i32 %t52, label %L2199 [ i32 1, label %L2200 ]
L2200:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13054)
          to label %L2201 unwind label %L2197
L2201:
  br label %L2198
L2197:
  %t55 = landingpad { ptr, i32 }
          cleanup
  br label %L2196
L2195:
  store i8 1, ptr @__finalize_failed
  br label %L2198
L2199:
  %t56 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L2202, label %L2203, !prof !0
L2202:
  br label %L2204
L2204:
  %t58 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t58)  ; a Finalize propagated an exception
  unreachable
L2203:
  store ptr %t48, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t47)  ; propagates after finalization
  unreachable
L2193:
  %t59 = call ptr @__ada_master_current()
  store ptr %t59, ptr %t60
  br label %L2205
L2207:
  %t61 = load ptr, ptr %t60
  call void @__ada_master_unwind(ptr %t61)
  br label %L2206
L2205:
  br label %L2209
L2209:
  %t62 = load i32, ptr %t5
  switch i32 %t62, label %L2210 [ i32 1, label %L2211 ]
L2211:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13054)
          to label %L2212 unwind label %L2208
L2212:
  br label %L2209
L2208:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L2207
L2206:
  store i8 1, ptr @__finalize_failed
  br label %L2209
L2210:
  %t66 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L2213, label %L2214, !prof !0
L2213:
  br label %L2204  ; a Finalize propagated an exception
L2214:
  ret i8 %t45
}


; ============================================================
; FUNCTION Equivalent_Keys
  ; [turboada-runtime-legacy.ada:6180:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__equivalent_keys_s3261134514(ptr nonnull readonly dereferenceable(16) %p0, ptr nonnull readonly dereferenceable(16) %p1) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [16 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_39
  %t13 = load i64, ptr @__rt_cbnd_39
  store i64 %t13, ptr %t12
  %t17 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_40
  %t18 = load i64, ptr @__rt_cbnd_40
  store i64 %t18, ptr %t17
  %held_s13057 = alloca [18 x i8], align 8  ; record type
  %t51 = alloca ptr
  %t54 = alloca i8
  %t57 = alloca ptr
  %t60 = alloca i8
  %t112 = alloca i1  ; whether the elements agree
  %t122 = alloca ptr
  %t132 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2216, label %L2215, !prof !1  ; stack extent probe
L2215:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2216
L2216:
  %left_s13055 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %right_s13056 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6181:10]
  ; RETURN from Equivalent_Keys
  ; [turboada-runtime-legacy.ada:6181:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2217
L2219:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2218
L2217:
  ; [turboada-runtime-legacy.ada:6181:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3919971034(ptr %left_s13055)
          to label %L2221 unwind label %L2220
L2221:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_39
  store i64 %t11, ptr %t12
  ; apply Lock (function)
  %t15 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3919971034(ptr %right_s13056)
          to label %L2222 unwind label %L2220
L2222:
  %t16 = ptrtoint ptr %t15 to i64
  store i64 %t16, ptr @__rt_cbnd_40
  store i64 %t16, ptr %t17
  %t19 = getelementptr i8, ptr %held_s13057, i64 0
  call void @llvm.memset.p0.i64(ptr %t19, i8 0, i64 18, i1 false)  ; cleared
  %t20 = getelementptr i8, ptr %held_s13057, i64 0
  %t21 = load i64, ptr %t12
  %t22 = inttoptr i64 %t21 to ptr
  %t23 = getelementptr i8, ptr %t20, i64 0  ; field
  store ptr %t22, ptr %t23  ; .Lock
  %t27 = sext i8 1 to i32
  %t28 = icmp sge i32 %t27, 0
  %t29 = icmp sle i32 %t27, 2
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L2224, label %L2223, !prof !1
L2223:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  %t32 = inttoptr i64 %t31 to ptr
  store ptr %t32, ptr @__current_exception  ; bound check
  %t33 = load ptr, ptr @__pending_detail
  store ptr %t33, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2219
L2224:
  %t34 = getelementptr i8, ptr %t20, i64 8  ; field
  store i8 1, ptr %t34  ; .Mode
  %t35 = load i64, ptr %t17
  %t36 = inttoptr i64 %t35 to ptr
  %t37 = getelementptr i8, ptr %t20, i64 9  ; field
  store ptr %t36, ptr %t37  ; .Other
  %t41 = sext i8 1 to i32
  %t42 = icmp sge i32 %t41, 0
  %t43 = icmp sle i32 %t41, 2
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L2226, label %L2225, !prof !1
L2225:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  %t46 = inttoptr i64 %t45 to ptr
  store ptr %t46, ptr @__current_exception  ; bound check
  %t47 = load ptr, ptr @__pending_detail
  store ptr %t47, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2219
L2226:
  %t48 = getelementptr i8, ptr %t20, i64 17  ; field
  store i8 1, ptr %t48  ; .Other_Mode
  %t49 = getelementptr i8, ptr %t20, i64 0  ; field
  %t50 = load ptr, ptr %t49  ; .Lock
  store ptr %t50, ptr %t51
  %t52 = getelementptr i8, ptr %t20, i64 8  ; field
  %t53 = load i8, ptr %t52  ; .Mode
  store i8 %t53, ptr %t54
  %t55 = getelementptr i8, ptr %t20, i64 9  ; field
  %t56 = load ptr, ptr %t55  ; .Other
  store ptr %t56, ptr %t57
  %t58 = getelementptr i8, ptr %t20, i64 17  ; field
  %t59 = load i8, ptr %t58  ; .Other_Mode
  store i8 %t59, ptr %t60
  %t61 = getelementptr i8, ptr %t20, i64 0  ; Lock disc bind
  %t62 = getelementptr i8, ptr %t20, i64 8  ; Mode disc bind
  %t63 = getelementptr i8, ptr %t20, i64 9  ; Other disc bind
  %t64 = getelementptr i8, ptr %t20, i64 17  ; Other_Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.initialize(ptr %held_s13057)
          to label %L2227 unwind label %L2220
L2227:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Equivalent_Keys (function)
  ; apply Key_Of (function)
  ; apply Checked (function)
  %t67 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s4270204692(ptr %left_s13055)
          to label %L2228 unwind label %L2220
L2228:
  %t68 = invoke {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_of_s2218471898(ptr %t67)
          to label %L2229 unwind label %L2220
L2229:
  %a.data = extractvalue {ptr, ptr} %t68, 0
  %t71 = icmp eq ptr %a.data, null
  br i1 %t71, label %L2230, label %L2231, !prof !0
L2230:
  %t72 = ptrtoint ptr @__exc.constraint_error to i64
  %t73 = inttoptr i64 %t72 to ptr
  store ptr %t73, ptr @__current_exception  ; access check (null dereference)
  %t74 = load ptr, ptr @__pending_detail
  store ptr %t74, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2219
L2231:
  ; apply Key_Of (function)
  ; apply Checked (function)
  %t76 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s4270204692(ptr %right_s13056)
          to label %L2232 unwind label %L2220
L2232:
  %t77 = invoke {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_of_s2218471898(ptr %t76)
          to label %L2233 unwind label %L2220
L2233:
  %a.data.79 = extractvalue {ptr, ptr} %t77, 0
  %t80 = icmp eq ptr %a.data.79, null
  br i1 %t80, label %L2234, label %L2235, !prof !0
L2234:
  %t81 = ptrtoint ptr @__exc.constraint_error to i64
  %t82 = inttoptr i64 %t81 to ptr
  store ptr %t82, ptr @__current_exception  ; access check (null dereference)
  %t83 = load ptr, ptr @__pending_detail
  store ptr %t83, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2219
L2235:
  %a.bounds = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t89 = sext i32 %a1.first to i64
  %t90 = sext i32 %a1.last to i64
  %t91 = sub i64 %t90, %t89
  %t92 = add i64 %t91, 1
  %t93 = icmp sgt i64 %t89, %t90
  %t94 = select i1 %t93, i64 0, i64 %t92
  %a.bounds.95 = extractvalue {ptr, ptr} %t77, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = sext i32 %a1.first.97 to i64
  %t101 = sext i32 %a1.last.99 to i64
  %t102 = sub i64 %t101, %t100
  %t103 = add i64 %t102, 1
  %t104 = icmp sgt i64 %t100, %t101
  %t105 = select i1 %t104, i64 0, i64 %t103
  %t106 = icmp eq i64 %t94, %t105
  %a.data.107 = extractvalue {ptr, ptr} %t68, 0
  %a.data.108 = extractvalue {ptr, ptr} %t77, 0
  %t109 = icmp eq i64 %t94, 0
  %t110 = icmp eq i64 %t105, 0
  %t111 = and i1 %t109, %t110
  store i1 %t106, ptr %t112
  br i1 %t106, label %L2236, label %L2237
L2236:
  %t113 = invoke i32 @memcmp (ptr %a.data.107, ptr %a.data.108, i64 %t94)
          to label %L2238 unwind label %L2220
L2238:
  %t114 = icmp eq i32 %t113, 0
  store i1 %t114, ptr %t112
  br label %L2237
L2237:
  %t115 = load i1, ptr %t112
  %t116 = or i1 %t111, %t115
  %t117 = zext i1 %t116 to i8
  br label %L2239
L2220:
  %t118 = landingpad { ptr, i32 }
          cleanup
  br label %L2219
L2218:
  %t119 = call i64 @__ada_current_exception()
  %t120 = load ptr, ptr @__reported_detail
  %t121 = call ptr @__ada_master_current()
  store ptr %t121, ptr %t122
  br label %L2240
L2242:
  %t123 = load ptr, ptr %t122
  call void @__ada_master_unwind(ptr %t123)
  br label %L2241
L2240:
  br label %L2244
L2244:
  %t124 = load i32, ptr %t5
  switch i32 %t124, label %L2245 [ i32 1, label %L2246 ]
L2246:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s13057)
          to label %L2247 unwind label %L2243
L2247:
  br label %L2244
L2243:
  %t127 = landingpad { ptr, i32 }
          cleanup
  br label %L2242
L2241:
  store i8 1, ptr @__finalize_failed
  br label %L2244
L2245:
  %t128 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t129 = icmp ne i8 %t128, 0
  br i1 %t129, label %L2248, label %L2249, !prof !0
L2248:
  br label %L2250
L2250:
  %t130 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t130)  ; a Finalize propagated an exception
  unreachable
L2249:
  store ptr %t120, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t119)  ; propagates after finalization
  unreachable
L2239:
  %t131 = call ptr @__ada_master_current()
  store ptr %t131, ptr %t132
  br label %L2251
L2253:
  %t133 = load ptr, ptr %t132
  call void @__ada_master_unwind(ptr %t133)
  br label %L2252
L2251:
  br label %L2255
L2255:
  %t134 = load i32, ptr %t5
  switch i32 %t134, label %L2256 [ i32 1, label %L2257 ]
L2257:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %held_s13057)
          to label %L2258 unwind label %L2254
L2258:
  br label %L2255
L2254:
  %t137 = landingpad { ptr, i32 }
          cleanup
  br label %L2253
L2252:
  store i8 1, ptr @__finalize_failed
  br label %L2255
L2256:
  %t138 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t139 = icmp ne i8 %t138, 0
  br i1 %t139, label %L2259, label %L2260, !prof !0
L2259:
  br label %L2250  ; a Finalize propagated an exception
L2260:
  ret i8 %t117
}


; ============================================================
; FUNCTION Equivalent_Keys
  ; [turboada-runtime-legacy.ada:6182:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__equivalent_keys_s3841890474(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %right_s13059 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_41
  %t13 = load i64, ptr @__rt_cbnd_41
  store i64 %t13, ptr %t12
  %held_s13060 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t77 = alloca i1  ; whether the elements agree
  %t87 = alloca ptr
  %t97 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2262, label %L2261, !prof !1  ; stack extent probe
L2261:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2262
L2262:
  %left_s13058 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %right_s13059
  ; [turboada-runtime-legacy.ada:6183:10]
  ; RETURN from Equivalent_Keys
  ; [turboada-runtime-legacy.ada:6183:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2263
L2265:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2264
L2263:
  ; [turboada-runtime-legacy.ada:6183:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3919971034(ptr %left_s13058)
          to label %L2267 unwind label %L2266
L2267:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_41
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13060, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13060, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L2269, label %L2268, !prof !1
L2268:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2265
L2269:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13060)
          to label %L2270 unwind label %L2266
L2270:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Equivalent_Keys (function)
  ; apply Key_Of (function)
  ; apply Checked (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s4270204692(ptr %left_s13058)
          to label %L2271 unwind label %L2266
L2271:
  %t41 = invoke {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_of_s2218471898(ptr %t40)
          to label %L2272 unwind label %L2266
L2272:
  %a.data = extractvalue {ptr, ptr} %t41, 0
  %t44 = icmp eq ptr %a.data, null
  br i1 %t44, label %L2273, label %L2274, !prof !0
L2273:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  %t46 = inttoptr i64 %t45 to ptr
  store ptr %t46, ptr @__current_exception  ; access check (null dereference)
  %t47 = load ptr, ptr @__pending_detail
  store ptr %t47, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2265
L2274:
  %t48 = load {ptr, ptr}, ptr %right_s13059
  %a.bounds = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t54 = sext i32 %a1.first to i64
  %t55 = sext i32 %a1.last to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %a.bounds.60 = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.60, i32 1
  %a1.last.64 = load i32, ptr %a1.last.addr.63
  %t65 = sext i32 %a1.first.62 to i64
  %t66 = sext i32 %a1.last.64 to i64
  %t67 = sub i64 %t66, %t65
  %t68 = add i64 %t67, 1
  %t69 = icmp sgt i64 %t65, %t66
  %t70 = select i1 %t69, i64 0, i64 %t68
  %t71 = icmp eq i64 %t59, %t70
  %a.data.72 = extractvalue {ptr, ptr} %t41, 0
  %a.data.73 = extractvalue {ptr, ptr} %t48, 0
  %t74 = icmp eq i64 %t59, 0
  %t75 = icmp eq i64 %t70, 0
  %t76 = and i1 %t74, %t75
  store i1 %t71, ptr %t77
  br i1 %t71, label %L2275, label %L2276
L2275:
  %t78 = invoke i32 @memcmp (ptr %a.data.72, ptr %a.data.73, i64 %t59)
          to label %L2277 unwind label %L2266
L2277:
  %t79 = icmp eq i32 %t78, 0
  store i1 %t79, ptr %t77
  br label %L2276
L2276:
  %t80 = load i1, ptr %t77
  %t81 = or i1 %t76, %t80
  %t82 = zext i1 %t81 to i8
  br label %L2278
L2266:
  %t83 = landingpad { ptr, i32 }
          cleanup
  br label %L2265
L2264:
  %t84 = call i64 @__ada_current_exception()
  %t85 = load ptr, ptr @__reported_detail
  %t86 = call ptr @__ada_master_current()
  store ptr %t86, ptr %t87
  br label %L2279
L2281:
  %t88 = load ptr, ptr %t87
  call void @__ada_master_unwind(ptr %t88)
  br label %L2280
L2279:
  br label %L2283
L2283:
  %t89 = load i32, ptr %t5
  switch i32 %t89, label %L2284 [ i32 1, label %L2285 ]
L2285:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13060)
          to label %L2286 unwind label %L2282
L2286:
  br label %L2283
L2282:
  %t92 = landingpad { ptr, i32 }
          cleanup
  br label %L2281
L2280:
  store i8 1, ptr @__finalize_failed
  br label %L2283
L2284:
  %t93 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t94 = icmp ne i8 %t93, 0
  br i1 %t94, label %L2287, label %L2288, !prof !0
L2287:
  br label %L2289
L2289:
  %t95 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t95)  ; a Finalize propagated an exception
  unreachable
L2288:
  store ptr %t85, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t84)  ; propagates after finalization
  unreachable
L2278:
  %t96 = call ptr @__ada_master_current()
  store ptr %t96, ptr %t97
  br label %L2290
L2292:
  %t98 = load ptr, ptr %t97
  call void @__ada_master_unwind(ptr %t98)
  br label %L2291
L2290:
  br label %L2294
L2294:
  %t99 = load i32, ptr %t5
  switch i32 %t99, label %L2295 [ i32 1, label %L2296 ]
L2296:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13060)
          to label %L2297 unwind label %L2293
L2297:
  br label %L2294
L2293:
  %t102 = landingpad { ptr, i32 }
          cleanup
  br label %L2292
L2291:
  store i8 1, ptr @__finalize_failed
  br label %L2294
L2295:
  %t103 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L2298, label %L2299, !prof !0
L2298:
  br label %L2289  ; a Finalize propagated an exception
L2299:
  ret i8 %t82
}


; ============================================================
; FUNCTION Equivalent_Keys
  ; [turboada-runtime-legacy.ada:6184:7]
; ============================================================
define i8 @sparrow__http__limits__bucket_maps__core__equivalent_keys_s2837363910({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(16) %p1) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %left_s13061 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_42
  %t13 = load i64, ptr @__rt_cbnd_42
  store i64 %t13, ptr %t12
  %held_s13063 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t77 = alloca i1  ; whether the elements agree
  %t87 = alloca ptr
  %t97 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2301, label %L2300, !prof !1  ; stack extent probe
L2300:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2301
L2301:
  store {ptr, ptr} %p0, ptr %left_s13061
  %right_s13062 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6185:10]
  ; RETURN from Equivalent_Keys
  ; [turboada-runtime-legacy.ada:6185:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2302
L2304:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2303
L2302:
  ; [turboada-runtime-legacy.ada:6185:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3919971034(ptr %right_s13062)
          to label %L2306 unwind label %L2305
L2306:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_42
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13063, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13063, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 1 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L2308, label %L2307, !prof !1
L2307:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2304
L2308:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 1, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13063)
          to label %L2309 unwind label %L2305
L2309:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Equivalent_Keys (function)
  %t39 = load {ptr, ptr}, ptr %left_s13061
  ; apply Key_Of (function)
  ; apply Checked (function)
  %t41 = invoke ptr @sparrow__http__limits__bucket_maps__core__checked_s4270204692(ptr %right_s13062)
          to label %L2310 unwind label %L2305
L2310:
  %t42 = invoke {ptr, ptr} @sparrow__http__limits__bucket_maps__core__key_of_s2218471898(ptr %t41)
          to label %L2311 unwind label %L2305
L2311:
  %a.data = extractvalue {ptr, ptr} %t42, 0
  %t45 = icmp eq ptr %a.data, null
  br i1 %t45, label %L2312, label %L2313, !prof !0
L2312:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  %t47 = inttoptr i64 %t46 to ptr
  store ptr %t47, ptr @__current_exception  ; access check (null dereference)
  %t48 = load ptr, ptr @__pending_detail
  store ptr %t48, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2304
L2313:
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t54 = sext i32 %a1.first to i64
  %t55 = sext i32 %a1.last to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %a.bounds.60 = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.60, i32 1
  %a1.last.64 = load i32, ptr %a1.last.addr.63
  %t65 = sext i32 %a1.first.62 to i64
  %t66 = sext i32 %a1.last.64 to i64
  %t67 = sub i64 %t66, %t65
  %t68 = add i64 %t67, 1
  %t69 = icmp sgt i64 %t65, %t66
  %t70 = select i1 %t69, i64 0, i64 %t68
  %t71 = icmp eq i64 %t59, %t70
  %a.data.72 = extractvalue {ptr, ptr} %t39, 0
  %a.data.73 = extractvalue {ptr, ptr} %t42, 0
  %t74 = icmp eq i64 %t59, 0
  %t75 = icmp eq i64 %t70, 0
  %t76 = and i1 %t74, %t75
  store i1 %t71, ptr %t77
  br i1 %t71, label %L2314, label %L2315
L2314:
  %t78 = invoke i32 @memcmp (ptr %a.data.72, ptr %a.data.73, i64 %t59)
          to label %L2316 unwind label %L2305
L2316:
  %t79 = icmp eq i32 %t78, 0
  store i1 %t79, ptr %t77
  br label %L2315
L2315:
  %t80 = load i1, ptr %t77
  %t81 = or i1 %t76, %t80
  %t82 = zext i1 %t81 to i8
  br label %L2317
L2305:
  %t83 = landingpad { ptr, i32 }
          cleanup
  br label %L2304
L2303:
  %t84 = call i64 @__ada_current_exception()
  %t85 = load ptr, ptr @__reported_detail
  %t86 = call ptr @__ada_master_current()
  store ptr %t86, ptr %t87
  br label %L2318
L2320:
  %t88 = load ptr, ptr %t87
  call void @__ada_master_unwind(ptr %t88)
  br label %L2319
L2318:
  br label %L2322
L2322:
  %t89 = load i32, ptr %t5
  switch i32 %t89, label %L2323 [ i32 1, label %L2324 ]
L2324:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13063)
          to label %L2325 unwind label %L2321
L2325:
  br label %L2322
L2321:
  %t92 = landingpad { ptr, i32 }
          cleanup
  br label %L2320
L2319:
  store i8 1, ptr @__finalize_failed
  br label %L2322
L2323:
  %t93 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t94 = icmp ne i8 %t93, 0
  br i1 %t94, label %L2326, label %L2327, !prof !0
L2326:
  br label %L2328
L2328:
  %t95 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t95)  ; a Finalize propagated an exception
  unreachable
L2327:
  store ptr %t85, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t84)  ; propagates after finalization
  unreachable
L2317:
  %t96 = call ptr @__ada_master_current()
  store ptr %t96, ptr %t97
  br label %L2329
L2331:
  %t98 = load ptr, ptr %t97
  call void @__ada_master_unwind(ptr %t98)
  br label %L2330
L2329:
  br label %L2333
L2333:
  %t99 = load i32, ptr %t5
  switch i32 %t99, label %L2334 [ i32 1, label %L2335 ]
L2335:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13063)
          to label %L2336 unwind label %L2332
L2336:
  br label %L2333
L2332:
  %t102 = landingpad { ptr, i32 }
          cleanup
  br label %L2331
L2330:
  store i8 1, ptr @__finalize_failed
  br label %L2333
L2334:
  %t103 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L2337, label %L2338, !prof !0
L2337:
  br label %L2328  ; a Finalize propagated an exception
L2338:
  ret i8 %t82
}


; ============================================================
; PROCEDURE Iterate
  ; [turboada-runtime-legacy.ada:6186:7]
; ============================================================
define void @sparrow__http__limits__bucket_maps__core__iterate_s3822454668(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [16 x i8], align 16  ; the state of the types this activation elaborates
  %process_s13065 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t12 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_43
  %t13 = load i64, ptr @__rt_cbnd_43
  store i64 %t13, ptr %t12
  %held_s13066 = alloca [9 x i8], align 8  ; record type
  %t32 = alloca ptr
  %t35 = alloca i8
  %t43 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_44
  %t44 = load i64, ptr @__rt_cbnd_44
  store i64 %t44, ptr %t43
  %busy_s13067 = alloca [9 x i8], align 8  ; record type
  %t63 = alloca ptr
  %t66 = alloca i8
  %node_s13068 = alloca ptr, align 8
  %t87 = alloca [16 x i8]  ; record aggregate
  %t102 = alloca ptr
  %t114 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2340, label %L2339, !prof !1  ; stack extent probe
L2339:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2340
L2340:
  %container_s13064 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %process_s13065
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2341
L2343:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2342
L2341:
  ; [turboada-runtime-legacy.ada:6187:9]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = invoke ptr @sparrow__http__limits__bucket_maps__core__lock_s3845938814(ptr %container_s13064)
          to label %L2345 unwind label %L2344
L2345:
  %t11 = ptrtoint ptr %t10 to i64
  store i64 %t11, ptr @__rt_cbnd_43
  store i64 %t11, ptr %t12
  %t14 = getelementptr i8, ptr %held_s13066, i64 0
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 9, i1 false)  ; cleared
  %t15 = getelementptr i8, ptr %held_s13066, i64 0
  %t16 = load i64, ptr %t12
  %t17 = inttoptr i64 %t16 to ptr
  %t18 = getelementptr i8, ptr %t15, i64 0  ; field
  store ptr %t17, ptr %t18  ; .Lock
  %t22 = sext i8 2 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 2
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L2347, label %L2346, !prof !1
L2346:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2343
L2347:
  %t29 = getelementptr i8, ptr %t15, i64 8  ; field
  store i8 2, ptr %t29  ; .Mode
  %t30 = getelementptr i8, ptr %t15, i64 0  ; field
  %t31 = load ptr, ptr %t30  ; .Lock
  store ptr %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t15, i64 8  ; field
  %t34 = load i8, ptr %t33  ; .Mode
  store i8 %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t15, i64 0  ; Lock disc bind
  %t37 = getelementptr i8, ptr %t15, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13066)
          to label %L2348 unwind label %L2344
L2348:
  store i32 1, ptr %t5
  ; [turboada-runtime-legacy.ada:6188:9]
  ; VAR Busy : ptr
  ; apply Counts (function)
  ; apply Data (function)
  %t40 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13064)
          to label %L2349 unwind label %L2344
L2349:
  %t41 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__counts_s2575174321(ptr %t40)
          to label %L2350 unwind label %L2344
L2350:
  %t42 = ptrtoint ptr %t41 to i64
  store i64 %t42, ptr @__rt_cbnd_44
  store i64 %t42, ptr %t43
  %t45 = getelementptr i8, ptr %busy_s13067, i64 0
  call void @llvm.memset.p0.i64(ptr %t45, i8 0, i64 9, i1 false)  ; cleared
  %t46 = getelementptr i8, ptr %busy_s13067, i64 0
  %t47 = load i64, ptr %t43
  %t48 = inttoptr i64 %t47 to ptr
  %t49 = getelementptr i8, ptr %t46, i64 0  ; field
  store ptr %t48, ptr %t49  ; .Counts
  %t53 = sext i8 0 to i32
  %t54 = icmp sge i32 %t53, 0
  %t55 = icmp sle i32 %t53, 1
  %t56 = and i1 %t54, %t55
  br i1 %t56, label %L2352, label %L2351, !prof !1
L2351:
  %t57 = ptrtoint ptr @__exc.constraint_error to i64
  %t58 = inttoptr i64 %t57 to ptr
  store ptr %t58, ptr @__current_exception  ; bound check
  %t59 = load ptr, ptr @__pending_detail
  store ptr %t59, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2343
L2352:
  %t60 = getelementptr i8, ptr %t46, i64 8  ; field
  store i8 0, ptr %t60  ; .Locking
  %t61 = getelementptr i8, ptr %t46, i64 0  ; field
  %t62 = load ptr, ptr %t61  ; .Counts
  store ptr %t62, ptr %t63
  %t64 = getelementptr i8, ptr %t46, i64 8  ; field
  %t65 = load i8, ptr %t64  ; .Locking
  store i8 %t65, ptr %t66
  %t67 = getelementptr i8, ptr %t46, i64 0  ; Counts disc bind
  %t68 = getelementptr i8, ptr %t46, i64 8  ; Locking disc bind
  invoke void @ada__containers__balanced_trees__hold.initialize(ptr %busy_s13067)
          to label %L2353 unwind label %L2344
L2353:
  store i32 2, ptr %t5
  ; [turboada-runtime-legacy.ada:6189:9]
  ; VAR Node : ptr
  ; apply First (function)
  ; apply Data (function)
  %t71 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13064)
          to label %L2354 unwind label %L2344
L2354:
  %t72 = add i32 0, 0
  %t73 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__first_s3502384298(ptr %t71, i32 %t72)
          to label %L2355 unwind label %L2344
L2355:
  store ptr %t73, ptr %node_s13068
  ; [turboada-runtime-legacy.ada:6191:11]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2356
  ; -- loop header (L2356)
L2356:
  ; -- WHILE condition
  %t75 = load ptr, ptr %node_s13068
  %t76 = inttoptr i64 0 to ptr
  %t77 = icmp ne ptr %t75, %t76
  %t78 = zext i1 %t77 to i8
  %t79 = icmp ne i8 %t78, 0
  br i1 %t79, label %L2357, label %L2358  ; WHILE cond -> body/exit
  ; -- loop body (L2357)
L2357:
  ; [turboada-runtime-legacy.ada:6192:13]
  ; apply Process (symbol)
  %t80 = load {ptr, ptr}, ptr %process_s13065
  %a.data = extractvalue {ptr, ptr} %t80, 0
  %a.bounds = extractvalue {ptr, ptr} %t80, 1
  %t83 = icmp eq ptr %a.data, null
  br i1 %t83, label %L2359, label %L2360, !prof !0
L2359:
  %t84 = ptrtoint ptr @__exc.constraint_error to i64
  %t85 = inttoptr i64 %t84 to ptr
  store ptr %t85, ptr @__current_exception  ; access check (null dereference)
  %t86 = load ptr, ptr @__pending_detail
  store ptr %t86, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2343
L2360:
  %t88 = getelementptr i8, ptr %t87, i64 0  ; field
  ; apply Data (function)
  %t90 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13064)
          to label %L2361 unwind label %L2344
L2361:
  store ptr %t90, ptr %t88
  %t91 = getelementptr i8, ptr %t87, i64 8  ; field
  %t92 = load ptr, ptr %node_s13068
  store ptr %t92, ptr %t91
  invoke void %a.data(ptr %a.bounds, ptr %t87)
          to label %L2362 unwind label %L2344
L2362:
  ; [turboada-runtime-legacy.ada:6193:13]
  ; ASSIGN Node :=
  ; apply Next (function)
  ; apply Data (function)
  %t94 = invoke ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13064)
          to label %L2363 unwind label %L2344
L2363:
  %t95 = load ptr, ptr %node_s13068
  %t96 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__next_s4241558549(ptr %t94, ptr %t95)
          to label %L2364 unwind label %L2344
L2364:
  store ptr %t96, ptr %node_s13068  ; assignment
  ; -- back to loop header
  br label %L2356
  ; -- END LOOP (L2358)
L2358:
  br label %L2365
L2344:
  %t98 = landingpad { ptr, i32 }
          cleanup
  br label %L2343
L2342:
  %t99 = call i64 @__ada_current_exception()
  %t100 = load ptr, ptr @__reported_detail
  %t101 = call ptr @__ada_master_current()
  store ptr %t101, ptr %t102
  br label %L2366
L2368:
  %t103 = load ptr, ptr %t102
  call void @__ada_master_unwind(ptr %t103)
  br label %L2367
L2366:
  br label %L2370
L2370:
  %t104 = load i32, ptr %t5
  switch i32 %t104, label %L2371 [ i32 1, label %L2372 i32 2, label %L2373 ]
L2373:
  store i32 1, ptr %t5
  invoke void @ada__containers__balanced_trees__hold.finalize(ptr %busy_s13067)
          to label %L2374 unwind label %L2369
L2374:
  br label %L2370
L2372:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13066)
          to label %L2375 unwind label %L2369
L2375:
  br label %L2370
L2369:
  %t109 = landingpad { ptr, i32 }
          cleanup
  br label %L2368
L2367:
  store i8 1, ptr @__finalize_failed
  br label %L2370
L2371:
  %t110 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L2376, label %L2377, !prof !0
L2376:
  br label %L2378
L2378:
  %t112 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t112)  ; a Finalize propagated an exception
  unreachable
L2377:
  store ptr %t100, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t99)  ; propagates after finalization
  unreachable
L2365:
  %t113 = call ptr @__ada_master_current()
  store ptr %t113, ptr %t114
  br label %L2379
L2381:
  %t115 = load ptr, ptr %t114
  call void @__ada_master_unwind(ptr %t115)
  br label %L2380
L2379:
  br label %L2383
L2383:
  %t116 = load i32, ptr %t5
  switch i32 %t116, label %L2384 [ i32 1, label %L2385 i32 2, label %L2386 ]
L2386:
  store i32 1, ptr %t5
  invoke void @ada__containers__balanced_trees__hold.finalize(ptr %busy_s13067)
          to label %L2387 unwind label %L2382
L2387:
  br label %L2383
L2385:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13066)
          to label %L2388 unwind label %L2382
L2388:
  br label %L2383
L2382:
  %t121 = landingpad { ptr, i32 }
          cleanup
  br label %L2381
L2380:
  store i8 1, ptr @__finalize_failed
  br label %L2383
L2384:
  %t122 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t123 = icmp ne i8 %t122, 0
  br i1 %t123, label %L2389, label %L2390, !prof !0
L2389:
  br label %L2378  ; a Finalize propagated an exception
L2390:
  ret void
}


; ============================================================
; FUNCTION Iterate
  ; [turboada-runtime-legacy.ada:6196:7]
; ============================================================
define i96 @sparrow__http__limits__bucket_maps__core__iterate_s2970992338(ptr nonnull readonly dereferenceable(16) %p0) inlinehint {
entry:
  %t5 = alloca [12 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2392, label %L2391, !prof !1  ; stack extent probe
L2391:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2392
L2392:
  %container_s13069 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6196:66]
  ; RETURN from Iterate
  %t6 = getelementptr i8, ptr %t5, i64 4  ; field
  ; apply Data (function)
  %t8 = call ptr @sparrow__http__limits__bucket_maps__core__data_s3049623695(ptr %container_s13069)
  store ptr %t8, ptr %t6
  %t9 = load i96, ptr %t5, align 1  ; the result travels in registers
  ret i96 %t9
}


; ============================================================
; FUNCTION First
  ; [turboada-runtime-legacy.ada:6197:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__core__first_s3017452418(ptr nonnull readonly dereferenceable(12) %p0) inlinehint personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t14 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_45
  %t15 = load i64, ptr @__rt_cbnd_45
  store i64 %t15, ptr %t14
  %held_s13071 = alloca [9 x i8], align 8  ; record type
  %t34 = alloca ptr
  %t37 = alloca i8
  %t50 = alloca i128, align 8  ; the result came back as a value
  %t55 = alloca ptr
  %t65 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2394, label %L2393, !prof !1  ; stack extent probe
L2393:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2394
L2394:
  %object_s13070 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6198:10]
  ; RETURN from First
  ; [turboada-runtime-legacy.ada:6198:10]
  ; DECLARE expression
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2395
L2397:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2396
L2395:
  ; [turboada-runtime-legacy.ada:6198:18]
  ; VAR Held : ptr
  ; apply Lock (function)
  %t10 = getelementptr i8, ptr %object_s13070, i64 4  ; field
  %t11 = load ptr, ptr %t10  ; .Data
  %t12 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__lock_s4167643390(ptr %t11)
          to label %L2399 unwind label %L2398
L2399:
  %t13 = ptrtoint ptr %t12 to i64
  store i64 %t13, ptr @__rt_cbnd_45
  store i64 %t13, ptr %t14
  %t16 = getelementptr i8, ptr %held_s13071, i64 0
  call void @llvm.memset.p0.i64(ptr %t16, i8 0, i64 9, i1 false)  ; cleared
  %t17 = getelementptr i8, ptr %held_s13071, i64 0
  %t18 = load i64, ptr %t14
  %t19 = inttoptr i64 %t18 to ptr
  %t20 = getelementptr i8, ptr %t17, i64 0  ; field
  store ptr %t19, ptr %t20  ; .Lock
  %t24 = sext i8 1 to i32
  %t25 = icmp sge i32 %t24, 0
  %t26 = icmp sle i32 %t24, 2
  %t27 = and i1 %t25, %t26
  br i1 %t27, label %L2401, label %L2400, !prof !1
L2400:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  %t29 = inttoptr i64 %t28 to ptr
  store ptr %t29, ptr @__current_exception  ; bound check
  %t30 = load ptr, ptr @__pending_detail
  store ptr %t30, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2397
L2401:
  %t31 = getelementptr i8, ptr %t17, i64 8  ; field
  store i8 1, ptr %t31  ; .Mode
  %t32 = getelementptr i8, ptr %t17, i64 0  ; field
  %t33 = load ptr, ptr %t32  ; .Lock
  store ptr %t33, ptr %t34
  %t35 = getelementptr i8, ptr %t17, i64 8  ; field
  %t36 = load i8, ptr %t35  ; .Mode
  store i8 %t36, ptr %t37
  %t38 = getelementptr i8, ptr %t17, i64 0  ; Lock disc bind
  %t39 = getelementptr i8, ptr %t17, i64 8  ; Mode disc bind
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %held_s13071)
          to label %L2402 unwind label %L2398
L2402:
  store i32 1, ptr %t5
  ; -- the value of the DECLARE expression
  ; apply Make (function)
  %t42 = getelementptr i8, ptr %object_s13070, i64 4  ; field
  %t43 = load ptr, ptr %t42  ; .Data
  ; apply First (function)
  %t45 = getelementptr i8, ptr %object_s13070, i64 4  ; field
  %t46 = load ptr, ptr %t45  ; .Data
  %t47 = add i32 0, 0
  %t48 = invoke ptr @sparrow__http__limits__bucket_maps__core__table__first_s3502384298(ptr %t46, i32 %t47)
          to label %L2403 unwind label %L2398
L2403:
  %t49 = invoke i128 @sparrow__http__limits__bucket_maps__core__make_s2717467466(ptr %t43, ptr %t48)
          to label %L2404 unwind label %L2398
L2404:
  store i128 %t49, ptr %t50, align 8
  br label %L2405
L2398:
  %t51 = landingpad { ptr, i32 }
          cleanup
  br label %L2397
L2396:
  %t52 = call i64 @__ada_current_exception()
  %t53 = load ptr, ptr @__reported_detail
  %t54 = call ptr @__ada_master_current()
  store ptr %t54, ptr %t55
  br label %L2406
L2408:
  %t56 = load ptr, ptr %t55
  call void @__ada_master_unwind(ptr %t56)
  br label %L2407
L2406:
  br label %L2410
L2410:
  %t57 = load i32, ptr %t5
  switch i32 %t57, label %L2411 [ i32 1, label %L2412 ]
L2412:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13071)
          to label %L2413 unwind label %L2409
L2413:
  br label %L2410
L2409:
  %t60 = landingpad { ptr, i32 }
          cleanup
  br label %L2408
L2407:
  store i8 1, ptr @__finalize_failed
  br label %L2410
L2411:
  %t61 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t62 = icmp ne i8 %t61, 0
  br i1 %t62, label %L2414, label %L2415, !prof !0
L2414:
  br label %L2416
L2416:
  %t63 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t63)  ; a Finalize propagated an exception
  unreachable
L2415:
  store ptr %t53, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t52)  ; propagates after finalization
  unreachable
L2405:
  %t64 = call ptr @__ada_master_current()
  store ptr %t64, ptr %t65
  br label %L2417
L2419:
  %t66 = load ptr, ptr %t65
  call void @__ada_master_unwind(ptr %t66)
  br label %L2418
L2417:
  br label %L2421
L2421:
  %t67 = load i32, ptr %t5
  switch i32 %t67, label %L2422 [ i32 1, label %L2423 ]
L2423:
  store i32 0, ptr %t5
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %held_s13071)
          to label %L2424 unwind label %L2420
L2424:
  br label %L2421
L2420:
  %t70 = landingpad { ptr, i32 }
          cleanup
  br label %L2419
L2418:
  store i8 1, ptr @__finalize_failed
  br label %L2421
L2422:
  %t71 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t72 = icmp ne i8 %t71, 0
  br i1 %t72, label %L2425, label %L2426, !prof !0
L2425:
  br label %L2416  ; a Finalize propagated an exception
L2426:
  %t73 = load i128, ptr %t50, align 1  ; the result travels in registers
  ret i128 %t73
}


; ============================================================
; FUNCTION Next
  ; [turboada-runtime-legacy.ada:6199:7]
; ============================================================
define i128 @sparrow__http__limits__bucket_maps__core__next_s4035428456(ptr nonnull readonly dereferenceable(12) %p0, ptr nonnull readonly dereferenceable(16) %p1) inlinehint {
entry:
  %t28 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2428, label %L2427, !prof !1  ; stack extent probe
L2427:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2428
L2428:
  %object_s13072 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s13073 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:6200:10]
  ; RETURN from Next
  ; [turboada-runtime-legacy.ada:6200:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %position_s13073, i64 8  ; field
  %t7 = load ptr, ptr %t6  ; .Node
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp ne ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check2432
Landthen_check2432:
  br i1 %t11, label %Landthen_right2430, label %Landthen_done2431
Landthen_right2430:
  %t13 = getelementptr i8, ptr %position_s13073, i64 0  ; field
  %t14 = load ptr, ptr %t13  ; .Data
  %t16 = getelementptr i8, ptr %object_s13072, i64 4  ; field
  %t17 = load ptr, ptr %t16  ; .Data
  %t18 = icmp ne ptr %t14, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br label %Landthen_merge2433
Landthen_merge2433:
  br label %Landthen_done2431
Landthen_done2431:
  %t21 = phi i1 [ false, %Landthen_check2432 ], [ %t20, %Landthen_merge2433 ]
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L2434, label %L2435  ; IF expression condition
L2434:
  ; [turboada-runtime-legacy.ada:6200:78]
  ; RAISE expression program_error
  %t24 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t24)  ; raise expression
  unreachable
L2436:
  %t25 = inttoptr i64 0 to ptr
  br label %L2437
L2437:
  br label %L2429
L2435:
  ; apply Next (function)
  %t27 = call i128 @sparrow__http__limits__bucket_maps__core__next_s3801477537(ptr %position_s13073)
  store i128 %t27, ptr %t28, align 8
  br label %L2438
L2438:
  br label %L2429
L2429:
  %t29 = phi ptr [ %t25, %L2437 ], [ %t28, %L2438 ]
  %t30 = load i128, ptr %t29, align 1  ; the result travels in registers
  ret i128 %t30
}


; Package body elaboration
define void @sparrow__http__limits__bucket_maps__core___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2440, label %L2439, !prof !1  ; stack extent probe
L2439:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2440
L2440:
  %t5 = load i1, ptr @sparrow__http__limits__bucket_maps__core__table__search.elab  ; access-before-elaboration flag of Search
  br i1 %t5, label %L2442, label %L2441, !prof !1
L2441:
  br label %L2443
L2443:
  %t6 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t6)  ; subprogram body not yet elaborated
  unreachable
L2442:
  call void @sparrow__http__limits__bucket_maps__core__search___elab()  ; nested package body
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__dispose_s3341962273.elab  ; Dispose body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__has_element_s3570158924.elab  ; Has_Element body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__has_element_s3828050460.elab  ; Has_Element body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core___3d_s3489441104.elab  ; = body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__tampering_with_cursors_prohibited_s2742487744.elab  ; Tampering_With_Cursors_Prohibited body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__tampering_with_elements_prohibited_s2742487744.elab  ; Tampering_With_Elements_Prohibited body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__empty_s3513639049.elab  ; Empty body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__capacity_s3375685480.elab  ; Capacity body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__reserve_capacity_s2172744402.elab  ; Reserve_Capacity body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__length_s3375685480.elab  ; Length body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__clear_s2680801627.elab  ; Clear body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__key_s3121013725.elab  ; Key body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__key_s2400963693.elab  ; Key body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__element_s3093867488.elab  ; Element body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__element_s2485532176.elab  ; Element body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__replace_element_s2703939120.elab  ; Replace_Element body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__query_element_s2931163104.elab  ; Query_Element body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__update_element_s3321344710.elab  ; Update_Element body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__constant_reference_s2670022814.elab  ; Constant_Reference body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__reference_s4078682797.elab  ; Reference body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__constant_reference_s2599938246.elab  ; Constant_Reference body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__reference_s3562117573.elab  ; Reference body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__assign_s3469665729.elab  ; Assign body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__copy_s3037220225.elab  ; Copy body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__move_s3469665729.elab  ; Move body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__insert_s3672091099.elab  ; Insert body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__insert_s4187239776.elab  ; Insert body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__insert_s2572138968.elab  ; Insert body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__include_s2572138968.elab  ; Include body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__replace_s2572138968.elab  ; Replace body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__exclude_s2982290019.elab  ; Exclude body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__delete_s2982290019.elab  ; Delete body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__delete_s3222681567.elab  ; Delete body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__first_s2611233269.elab  ; First body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__next_s3801477537.elab  ; Next body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__next_s3569651353.elab  ; Next body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__next_s3815112497.elab  ; Next body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__next_s3222681567.elab  ; Next body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__find_s3978473897.elab  ; Find body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__element_s2752684920.elab  ; Element body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__contains_s2757883444.elab  ; Contains body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__equivalent_keys_s3261134514.elab  ; Equivalent_Keys body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__equivalent_keys_s3841890474.elab  ; Equivalent_Keys body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__equivalent_keys_s2837363910.elab  ; Equivalent_Keys body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__iterate_s3822454668.elab  ; Iterate body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__iterate_s2970992338.elab  ; Iterate body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__first_s3017452418.elab  ; First body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core__next_s4035428456.elab  ; Next body elaborated
  store i1 true, ptr @sparrow__http__limits__bucket_maps__core.elab  ; Core body elaborated
  ret void
}


; ============================================================
; FUNCTION Empty
  ; [turboada-runtime-legacy.ada:3888:5]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__empty_s2348425768(i32 %p0) inlinehint personality ptr @__ada_personality {
entry:
  %capacity_s13091 = alloca i32
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t13 = alloca ptr  ; anonymous object
  store ptr null, ptr %t13
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2445, label %L2444, !prof !1  ; stack extent probe
L2444:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2445
L2445:
  store i32 %p0, ptr %capacity_s13091
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2446
L2448:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2447
L2446:
  ; [turboada-runtime-legacy.ada:3888:76]
  ; RETURN from Empty
  %t9 = invoke ptr @__ada_sec_stack_alloc(i64 16)  ; the result, built where it is returned
          to label %L2450 unwind label %L2449
L2450:
  ; apply Empty (function)
  %t10 = load i32, ptr %capacity_s13091
  %t11 = add i32 0, 2147483647  ; Last'LAST
  %t12 = invoke ptr @sparrow__http__limits__bucket_maps__core__empty_s3513639049(i32 %t10, i32 %t11)
          to label %L2451 unwind label %L2449
L2451:
  store ptr %t12, ptr %t13
  store i32 1, ptr %t5
  call void @llvm.memcpy.p0.p0.i64(ptr %t9, ptr %t12, i64 16, i1 false)  ; record return copy
  store ptr null, ptr %t13
  store i32 0, ptr %t5
  ret ptr %t9
L2449:
  %t15 = landingpad { ptr, i32 }
          cleanup
  br label %L2448
L2447:
  call void @__ada_reraise()
  unreachable
L2452:
  br label %L2453
L2453:
  %t16 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t16)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Copy
  ; [turboada-runtime-legacy.ada:3906:5]
; ============================================================
define ptr @sparrow__http__limits__bucket_maps__copy_s3749677720(ptr nonnull readonly dereferenceable(16) %p0, i32 %p1) inlinehint personality ptr @__ada_personality {
entry:
  %capacity_s13111 = alloca i32
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t14 = alloca ptr  ; anonymous object
  store ptr null, ptr %t14
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2455, label %L2454, !prof !1  ; stack extent probe
L2454:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2455
L2455:
  %source_s13110 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %capacity_s13111
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2456
L2458:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2457
L2456:
  ; [turboada-runtime-legacy.ada:3906:87]
  ; RETURN from Copy
  %t9 = invoke ptr @__ada_sec_stack_alloc(i64 16)  ; the result, built where it is returned
          to label %L2460 unwind label %L2459
L2460:
  ; apply Copy (function)
  %t11 = load i32, ptr %capacity_s13111
  %t12 = add i32 0, 2147483647  ; Last'LAST
  %t13 = invoke ptr @sparrow__http__limits__bucket_maps__core__copy_s3037220225(ptr %source_s13110, i32 %t11, i32 %t12)
          to label %L2461 unwind label %L2459
L2461:
  store ptr %t13, ptr %t14
  store i32 1, ptr %t5
  call void @llvm.memcpy.p0.p0.i64(ptr %t9, ptr %t13, i64 16, i1 false)  ; record return copy
  store ptr null, ptr %t14
  store i32 0, ptr %t5
  ret ptr %t9
L2459:
  %t16 = landingpad { ptr, i32 }
          cleanup
  br label %L2458
L2457:
  call void @__ada_reraise()
  unreachable
L2462:
  br label %L2463
L2463:
  %t17 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t17)  ; missing return
  unreachable
}


; Instance binding + spec elaboration
define void @sparrow__http__limits__bucket_maps___elab() {
entry:
  %t8 = alloca i32  ; finalization cursor
  %t10 = alloca ptr
  %t19 = alloca i32  ; finalization cursor
  %t21 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2465, label %L2464, !prof !1  ; stack extent probe
L2464:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2465
L2465:
  call void @sparrow__http__limits__bucket_maps__keys___elab()  ; nested package body
  call void @sparrow__http__limits__bucket_maps__elements___elab()  ; nested package body
  store i8 0, ptr @sparrow__http__limits__bucket_maps__core__task_safe_s12633
  store i8 0, ptr @sparrow__http__limits__bucket_maps__core__table__task_safe_s12706
  store i8 0, ptr @sparrow__http__limits__bucket_maps__core__table__guard__task_safe_s12715
  call void @sparrow__http__limits__bucket_maps__core__table__guard___elab()  ; nested package body
  call void @sparrow__http__limits__bucket_maps__core__table___elab()  ; nested package body
  store i32 0, ptr %t8
  %t9 = call ptr @__ada_master_current()
  store ptr %t9, ptr %t10
  br label %L2466
L2468:
  %t11 = load ptr, ptr %t10
  call void @__ada_master_unwind(ptr %t11)
  br label %L2467
L2466:
  ; elaborate Empty_Map
  %t13 = getelementptr i8, ptr @sparrow__http__limits__bucket_maps__core__empty_map, i64 0
  %t14 = getelementptr i8, ptr %t13, i64 0  ; field
  %t15 = add i32 0, 2147483647  ; Last'LAST
  store i32 %t15, ptr %t14
  %t16 = getelementptr i8, ptr %t13, i64 4  ; field
  %t17 = getelementptr i8, ptr %t16, i64 4  ; field
  %t18 = inttoptr i64 0 to ptr
  store ptr %t18, ptr %t17
  br label %L2470
L2467:
  call void @__ada_reraise()
  unreachable
L2470:
  store i32 0, ptr %t19
  %t20 = call ptr @__ada_master_current()
  store ptr %t20, ptr %t21
  br label %L2471
L2473:
  %t22 = load ptr, ptr %t21
  call void @__ada_master_unwind(ptr %t22)
  br label %L2472
L2471:
  ; controlled Empty_Map
  br label %L2475
L2472:
  call void @__ada_reraise()
  unreachable
L2475:
  ; elaborate No_Element
  %t24 = getelementptr i8, ptr @sparrow__http__limits__bucket_maps__core__no_element, i64 0
  %t25 = getelementptr i8, ptr %t24, i64 0  ; field
  %t26 = inttoptr i64 0 to ptr
  store ptr %t26, ptr %t25
  %t27 = getelementptr i8, ptr %t24, i64 8  ; field
  %t28 = inttoptr i64 0 to ptr
  store ptr %t28, ptr %t27
  call void @sparrow__http__limits__bucket_maps__core___elab()  ; nested package body
  %t32 = icmp sge i32 2147483647, 0
  %t33 = icmp sle i32 2147483647, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L2477, label %L2476, !prof !1
L2476:
  br label %L2478
L2478:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t35)  ; bound check
  unreachable
L2477:
  ; elaborate Empty_Map
  store ptr @sparrow__http__limits__bucket_maps__core__empty_map, ptr @sparrow__http__limits__bucket_maps__empty_map__renamed_addr
  ; elaborate No_Element
  store ptr @sparrow__http__limits__bucket_maps__core__no_element, ptr @sparrow__http__limits__bucket_maps__no_element__renamed_addr
  ret void
}


define void @sparrow__http__limits__bucket_maps___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  store i32 1, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L2479
L2481:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L2480
L2479:
  br label %L2483
L2483:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L2484 [ i32 1, label %L2485 ]
L2485:
  store i32 0, ptr %t1
  invoke void @sparrow__http__limits__bucket_maps__core__map.finalize(ptr @sparrow__http__limits__bucket_maps__core__empty_map)
          to label %L2486 unwind label %L2482
L2486:
  br label %L2483
L2482:
  %t8 = landingpad { ptr, i32 }
          cleanup
  br label %L2481
L2480:
  store i8 1, ptr @__finalize_failed
  br label %L2483
L2484:
  %t9 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L2487, label %L2488, !prof !0
L2487:
  br label %L2489
L2489:
  %t11 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t11)  ; a Finalize propagated an exception
  unreachable
L2488:
  ret void
}
; Protected type: Shard
  ; [sparrow-http-limits.ads:88:4]
  ; CONST Shard_Count : i32
  ; [sparrow-http-limits.adb:13:4]
  ; VAR Ptr_Bucket_Shards__COLLECTION : ptr
@sparrow__http__limits__ptr_bucket_shards__collection = global ptr null, align 8
  ; [sparrow-http-limits.adb:16:4]
  ; CONST Refused : ptr
@sparrow__http__limits__refused = global [4 x i8] zeroinitializer, align 8

; Protected body: Shard

; ============================================================
; PROCEDURE Take
  ; [sparrow-http-limits.adb:21:7]
; ============================================================
define void @sparrow__http__limits__shard__take_s4224097211(ptr %__po, {ptr, ptr} %p0, double %p1, i32 %p2, i32 %p3, ptr nonnull noalias nocapture dereferenceable(1) %p4, ptr nonnull noalias nocapture dereferenceable(4) %p5) {
entry:
  %__frame_base = alloca i8, i64 56, align 16
  %key_s13147 = alloca {ptr, ptr}
  %burst_s13149 = alloca i32
  %now_s13210 = getelementptr i8, ptr %__frame_base, i64 16  ; Now in the activation record
  %full_s13211 = getelementptr i8, ptr %__frame_base, i64 24  ; Full in the activation record
  %position_s13212 = alloca [16 x i8], align 8  ; record type
  %t21 = alloca i128, align 8  ; the result came back as a value
  %current_s13213 = alloca [16 x i8], align 8  ; record type
  %t42 = alloca [16 x i8]  ; record aggregate
  %t54 = alloca [16 x i8]  ; record aggregate
  %t58 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2491, label %L2490, !prof !1  ; stack extent probe
L2490:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2491
L2491:
  ; Frame for nested function access
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %t6 = getelementptr i8, ptr %__frame_base, i64 32  ; the protected object, for nested bodies
  store ptr %__po, ptr %t6
  %t7 = getelementptr i8, ptr %__frame_base, i64 40
  store i32 %__po_level, ptr %t7
  %sparrow__http__limits__shard__buckets_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  store {ptr, ptr} %p0, ptr %key_s13147
  %rate_s13148 = getelementptr i8, ptr %__frame_base, i64 0
  store double %p1, ptr %rate_s13148
  store i32 %p2, ptr %burst_s13149
  %max_keys_s13150 = getelementptr i8, ptr %__frame_base, i64 8
  store i32 %p3, ptr %max_keys_s13150
  %allowed_s13151 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %retry_after_s13152 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  ; [sparrow-http-limits.adb:30:10]
  ; CONST Now : i64
  %t8 = call i64 @sparrow__os__monotonic_s2385909576()
  %t9 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t10 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t11 = icmp sge i64 %t8, %t9
  %t12 = icmp sle i64 %t8, %t10
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L2493, label %L2492, !prof !1
L2492:
  br label %L2494
L2494:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L2493:
  store i64 %t8, ptr %now_s13210
  ; [sparrow-http-limits.adb:31:10]
  ; CONST Full : double
  ; apply LONG_FLOAT (type conversion)
  %t15 = load i32, ptr %burst_s13149
  %t16 = sitofp i32 %t15 to double
  store double %t16, ptr %full_s13211
  ; [sparrow-http-limits.adb:32:10]
  ; CONST Position : ptr
  ; apply Find (function)
  %t19 = load {ptr, ptr}, ptr %key_s13147
  %t20 = call i128 @sparrow__http__limits__bucket_maps__core__find_s3978473897(ptr %sparrow__http__limits__shard__buckets_s0, {ptr, ptr} %t19)
  store i128 %t20, ptr %t21, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %position_s13212, ptr %t21, i64 16, i1 false)
  ; [sparrow-http-limits.adb:33:10]
  ; VAR Current : ptr
  %t23 = getelementptr i8, ptr %current_s13213, i64 0
  call void @llvm.memset.p0.i64(ptr %t23, i8 0, i64 16, i1 false)  ; cleared
  %t24 = getelementptr i8, ptr %current_s13213, i64 0
  store i1 true, ptr @refilled_s13214.elab  ; Refilled body elaborated
  store i1 true, ptr @make_room_s13216.elab  ; Make_Room body elaborated
  ; [sparrow-http-limits.adb:59:10]
  ; IF statement
  ; -- evaluate condition
  %t26 = load ptr, ptr @sparrow__http__limits__bucket_maps__no_element__renamed_addr  ; renamed address
  %t27 = call i1 @_ada_eq_Cursor_462(ptr %position_s13212, ptr %t26)
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L2496, label %L2497  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2496:
  ; [sparrow-http-limits.adb:60:13]
  ; IF statement
  ; -- evaluate condition
  ; apply NATURAL (type conversion)
  ; apply Length (function)
  %t31 = call i32 @sparrow__http__limits__bucket_maps__core__length_s3375685480(ptr %sparrow__http__limits__shard__buckets_s0)
  %t34 = icmp sge i32 %t31, 0
  %t35 = icmp sle i32 %t31, 2147483647
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L2500, label %L2499, !prof !1
L2499:
  br label %L2494  ; bound check
L2500:
  %t37 = load i32, ptr %max_keys_s13150
  %t38 = icmp sge i32 %t31, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L2501, label %L2502  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2501:
  ; [sparrow-http-limits.adb:61:16]
  ; CALL Make_Room
  ; apply Make_Room (procedure)
  call void @make_room_s13216(ptr %__frame_base)
  br label %L2498
L2502:
  br label %L2498
  ; -- END IF
L2498:
  ; [sparrow-http-limits.adb:63:13]
  ; ASSIGN Current :=
  %t43 = getelementptr i8, ptr %t42, i64 0  ; field
  %t44 = load double, ptr %full_s13211
  store double %t44, ptr %t43
  %t45 = getelementptr i8, ptr %t42, i64 8  ; field
  %t46 = load i64, ptr %now_s13210
  %t47 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t48 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t49 = icmp sge i64 %t46, %t47
  %t50 = icmp sle i64 %t46, %t48
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L2504, label %L2503, !prof !1
L2503:
  br label %L2494  ; bound check
L2504:
  store i64 %t46, ptr %t45
  call void @llvm.memmove.p0.p0.i64(ptr %current_s13213, ptr %t42, i64 16, i1 false)
  br label %L2495
L2497:
  ; -- ELSE branch
  ; [sparrow-http-limits.adb:65:13]
  ; ASSIGN Current :=
  %t55 = getelementptr i8, ptr %t54, i64 0  ; field
  ; apply Refilled (function)
  ; apply Element (function)
  %t57 = call i128 @sparrow__http__limits__bucket_maps__core__element_s3093867488(ptr %position_s13212)
  store i128 %t57, ptr %t58, align 8
  %t59 = call double @refilled_s13214(ptr %__frame_base, ptr %t58)
  store double %t59, ptr %t55
  %t60 = getelementptr i8, ptr %t54, i64 8  ; field
  %t61 = load i64, ptr %now_s13210
  %t62 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t63 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t64 = icmp sge i64 %t61, %t62
  %t65 = icmp sle i64 %t61, %t63
  %t66 = and i1 %t64, %t65
  br i1 %t66, label %L2506, label %L2505, !prof !1
L2505:
  br label %L2494  ; bound check
L2506:
  store i64 %t61, ptr %t60
  call void @llvm.memmove.p0.p0.i64(ptr %current_s13213, ptr %t54, i64 16, i1 false)
  br label %L2495
  ; -- END IF
L2495:
  ; [sparrow-http-limits.adb:68:10]
  ; ASSIGN Allowed :=
  %t69 = getelementptr i8, ptr %current_s13213, i64 0  ; field
  %t70 = load double, ptr %t69  ; .Tokens
  %t72 = fcmp oge double %t70, 0x3FF0000000000000
  %t73 = zext i1 %t72 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t73, ptr %allowed_s13151  ; assignment
  ; [sparrow-http-limits.adb:69:10]
  ; IF statement
  ; -- evaluate condition
  %t75 = load i8, ptr %allowed_s13151
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L2508, label %L2509  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2508:
  ; [sparrow-http-limits.adb:70:13]
  ; ASSIGN .Tokens :=
  %t78 = getelementptr i8, ptr %current_s13213, i64 0  ; field
  %t80 = getelementptr i8, ptr %current_s13213, i64 0  ; field
  %t81 = load double, ptr %t80  ; .Tokens
  %t83 = fsub double %t81, 0x3FF0000000000000
  store double %t83, ptr %t78  ; assignment
  ; [sparrow-http-limits.adb:71:13]
  ; ASSIGN Retry_After :=
  %t84 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t84, ptr %retry_after_s13152  ; assignment
  br label %L2507
L2509:
  ; -- ELSE branch
  ; [sparrow-http-limits.adb:73:13]
  ; ASSIGN Retry_After :=
  %t87 = add i32 0, 1
  ; apply NATURAL (type conversion)
  ; apply Ceiling (function)
  %t90 = getelementptr i8, ptr %current_s13213, i64 0  ; field
  %t91 = load double, ptr %t90  ; .Tokens
  %t92 = fsub double 0x3FF0000000000000, %t91
  %t93 = load double, ptr %rate_s13148
  %t95 = fcmp oeq double %t93, 0.0
  br i1 %t95, label %L2510, label %L2511, !prof !0
L2510:
  br label %L2494  ; float division by zero
L2511:
  %t94 = fdiv double %t92, %t93
  %t96 = call double @sparrow__ceiling_s2973613743(double %t94)
  %t97 = call double @llvm.round.f64(double %t96)
  %t98 = fcmp oge double %t97, 0xC1E0000000000000
  %t99 = fcmp olt double %t97, 0x41E0000000000000
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L2513, label %L2512, !prof !1
L2512:
  br label %L2494  ; real value outside the integer target's representation
L2513:
  %t101 = fptosi double %t97 to i32
  %t104 = icmp sge i32 %t101, 0
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L2515, label %L2514, !prof !1
L2514:
  br label %L2494  ; bound check
L2515:
  %t107 = icmp sgt i32 %t87, %t101
  %t86 = select i1 %t107, i32 %t87, i32 %t101  ; 'MAX
  %t111 = icmp sge i32 %t86, 0
  %t112 = icmp sle i32 %t86, 2147483647
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L2517, label %L2516, !prof !1
L2516:
  br label %L2494  ; bound check
L2517:
  store i32 %t86, ptr %retry_after_s13152  ; assignment
  br label %L2507
  ; -- END IF
L2507:
  ; [sparrow-http-limits.adb:76:10]
  ; IF statement
  ; -- evaluate condition
  %t115 = load ptr, ptr @sparrow__http__limits__bucket_maps__no_element__renamed_addr  ; renamed address
  %t116 = call i1 @_ada_eq_Cursor_462(ptr %position_s13212, ptr %t115)
  %t117 = zext i1 %t116 to i8
  %t118 = icmp ne i8 %t117, 0
  br i1 %t118, label %L2519, label %L2520  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2519:
  ; [sparrow-http-limits.adb:77:13]
  ; CALL Insert
  ; apply Insert (procedure)
  %t120 = load {ptr, ptr}, ptr %key_s13147
  call void @sparrow__http__limits__bucket_maps__core__insert_s2572138968(ptr %sparrow__http__limits__shard__buckets_s0, {ptr, ptr} %t120, ptr %current_s13213)
  %t123 = getelementptr i8, ptr %sparrow__http__limits__shard__buckets_s0, i64 0  ; field
  %t124 = load i32, ptr %t123  ; .Limit
  %t125 = icmp eq i32 %t124, 2147483647
  br i1 %t125, label %L2522, label %L2521, !prof !1
L2521:
  br label %L2494  ; discriminant check failed
L2522:
  br label %L2518
L2520:
  ; -- ELSE branch
  ; [sparrow-http-limits.adb:79:13]
  ; CALL Replace_Element
  ; apply Replace_Element (procedure)
  call void @sparrow__http__limits__bucket_maps__core__replace_element_s2703939120(ptr %sparrow__http__limits__shard__buckets_s0, ptr %position_s13212, ptr %current_s13213)
  %t130 = getelementptr i8, ptr %sparrow__http__limits__shard__buckets_s0, i64 0  ; field
  %t131 = load i32, ptr %t130  ; .Limit
  %t132 = icmp eq i32 %t131, 2147483647
  br i1 %t132, label %L2524, label %L2523, !prof !1
L2523:
  br label %L2494  ; discriminant check failed
L2524:
  br label %L2518
  ; -- END IF
L2518:
  ret void
}


; ============================================================
; PROCEDURE Make_Room (nested)
  ; [sparrow-http-limits.adb:40:10]
; ============================================================
define internal void @make_room_s13216(ptr %__parent_frame) {
entry:
  %next_s13217 = alloca [16 x i8], align 8  ; record type
  %t10 = alloca i128, align 8  ; the result came back as a value
  %oldest_s13218 = alloca [16 x i8], align 8  ; record type
  %here_s13219 = alloca [16 x i8], align 8  ; record type
  %t29 = alloca i128, align 8  ; the result came back as a value
  %t33 = alloca i128, align 8  ; the result came back as a value
  %t53 = alloca i128, align 8  ; the result came back as a value
  %t58 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2526, label %L2525, !prof !1  ; stack extent probe
L2525:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2526
L2526:
  %__frame.max_keys_s13150 = getelementptr i8, ptr %__parent_frame, i64 8
  %__frame.full_s13211 = getelementptr i8, ptr %__parent_frame, i64 24
  %t5 = getelementptr i8, ptr %__parent_frame, i64 32  ; the protected object
  %__po = load ptr, ptr %t5
  %t6 = getelementptr i8, ptr %__parent_frame, i64 40
  %__po_level = load i32, ptr %t6
  %sparrow__http__limits__shard__buckets_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  ; [sparrow-http-limits.adb:41:13]
  ; VAR Next : ptr
  ; apply First (function)
  %t9 = call i128 @sparrow__http__limits__bucket_maps__core__first_s2611233269(ptr %sparrow__http__limits__shard__buckets_s0)
  store i128 %t9, ptr %t10, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %next_s13217, ptr %t10, i64 16, i1 false)
  ; [sparrow-http-limits.adb:42:13]
  ; VAR Oldest : ptr
  %t13 = load ptr, ptr @sparrow__http__limits__bucket_maps__no_element__renamed_addr  ; renamed address
  call void @llvm.memmove.p0.p0.i64(ptr %oldest_s13218, ptr %t13, i64 16, i1 false)
  ; [sparrow-http-limits.adb:43:13]
  ; VAR Here : ptr
  %t15 = getelementptr i8, ptr %here_s13219, i64 0
  call void @llvm.memset.p0.i64(ptr %t15, i8 0, i64 16, i1 false)  ; cleared
  %t16 = getelementptr i8, ptr %here_s13219, i64 0
  %t17 = getelementptr i8, ptr %t16, i64 0  ; Data
  store ptr null, ptr %t17  ; access default = null
  %t18 = getelementptr i8, ptr %t16, i64 8  ; Node
  store ptr null, ptr %t18  ; access default = null
  ; [sparrow-http-limits.adb:45:13]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2527
  ; -- loop header (L2527)
L2527:
  ; -- WHILE condition
  ; apply Has_Element (function)
  %t21 = call i8 @sparrow__http__limits__bucket_maps__core__has_element_s3570158924(ptr %next_s13217)
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L2528, label %L2529  ; WHILE cond -> body/exit
  ; -- loop body (L2528)
L2528:
  ; [sparrow-http-limits.adb:46:16]
  ; ASSIGN Here :=
  call void @llvm.memmove.p0.p0.i64(ptr %here_s13219, ptr %next_s13217, i64 16, i1 false)
  ; [sparrow-http-limits.adb:47:16]
  ; ASSIGN Next :=
  ; apply Next (function)
  %t28 = call i128 @sparrow__http__limits__bucket_maps__core__next_s3801477537(ptr %next_s13217)
  store i128 %t28, ptr %t29, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %next_s13217, ptr %t29, i64 16, i1 false)
  ; [sparrow-http-limits.adb:48:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Refilled (function)
  ; apply Element (function)
  %t32 = call i128 @sparrow__http__limits__bucket_maps__core__element_s3093867488(ptr %here_s13219)
  store i128 %t32, ptr %t33, align 8
  %t34 = call double @refilled_s13214(ptr %__parent_frame, ptr %t33)
  %t35 = load double, ptr %__frame.full_s13211
  %t36 = fcmp oge double %t34, %t35
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L2531, label %L2532  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2531:
  ; [sparrow-http-limits.adb:49:19]
  ; CALL Delete
  ; apply Delete (procedure)
  call void @sparrow__http__limits__bucket_maps__core__delete_s3222681567(ptr %sparrow__http__limits__shard__buckets_s0, ptr %here_s13219)
  %t42 = getelementptr i8, ptr %sparrow__http__limits__shard__buckets_s0, i64 0  ; field
  %t43 = load i32, ptr %t42  ; .Limit
  %t44 = icmp eq i32 %t43, 2147483647
  br i1 %t44, label %L2534, label %L2533, !prof !1
L2533:
  br label %L2535
L2535:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; discriminant check failed
  unreachable
L2534:
  br label %L2530

  ; -- ELSIF #1
  ; [sparrow-http-limits.adb:50:16]
L2532:
  %t47 = load ptr, ptr @sparrow__http__limits__bucket_maps__no_element__renamed_addr  ; renamed address
  %t48 = call i1 @_ada_eq_Cursor_462(ptr %oldest_s13218, ptr %t47)
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br label %Lorelse_check2538
Lorelse_check2538:
  br i1 %t50, label %Lorelse_done2537, label %Lorelse_right2536
Lorelse_right2536:
  ; apply Element (function)
  %t52 = call i128 @sparrow__http__limits__bucket_maps__core__element_s3093867488(ptr %here_s13219)
  store i128 %t52, ptr %t53, align 8
  %t54 = getelementptr i8, ptr %t53, i64 8  ; field
  %t55 = load i64, ptr %t54  ; .Updated
  ; apply Element (function)
  %t57 = call i128 @sparrow__http__limits__bucket_maps__core__element_s3093867488(ptr %oldest_s13218)
  store i128 %t57, ptr %t58, align 8
  %t59 = getelementptr i8, ptr %t58, i64 8  ; field
  %t60 = load i64, ptr %t59  ; .Updated
  %t61 = icmp slt i64 %t55, %t60
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br label %Lorelse_merge2539
Lorelse_merge2539:
  br label %Lorelse_done2537
Lorelse_done2537:
  %t64 = phi i1 [ true, %Lorelse_check2538 ], [ %t63, %Lorelse_merge2539 ]
  %t65 = zext i1 %t64 to i8
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L2540, label %L2541  ; ELSIF cond
L2540:
  ; [sparrow-http-limits.adb:51:19]
  ; ASSIGN Oldest :=
  call void @llvm.memmove.p0.p0.i64(ptr %oldest_s13218, ptr %here_s13219, i64 16, i1 false)
  br label %L2530
L2541:
  br label %L2530
  ; -- END IF
L2530:
  ; -- back to loop header
  br label %L2527
  ; -- END LOOP (L2529)
L2529:
  ; [sparrow-http-limits.adb:54:13]
  ; IF statement
  ; -- evaluate condition
  ; apply NATURAL (type conversion)
  ; apply Length (function)
  %t71 = call i32 @sparrow__http__limits__bucket_maps__core__length_s3375685480(ptr %sparrow__http__limits__shard__buckets_s0)
  %t74 = icmp sge i32 %t71, 0
  %t75 = icmp sle i32 %t71, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L2544, label %L2543, !prof !1
L2543:
  br label %L2535  ; bound check
L2544:
  %t77 = load i32, ptr %__frame.max_keys_s13150
  %t78 = icmp sge i32 %t71, %t77
  %t79 = zext i1 %t78 to i8
  %t80 = icmp ne i8 %t79, 0
  br label %Landthen_check2547
Landthen_check2547:
  br i1 %t80, label %Landthen_right2545, label %Landthen_done2546
Landthen_right2545:
  %t82 = load ptr, ptr @sparrow__http__limits__bucket_maps__no_element__renamed_addr  ; renamed address
  %t83 = call i1 @_ada_eq_Cursor_462(ptr %oldest_s13218, ptr %t82)
  %t84 = xor i1 %t83, 1
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br label %Landthen_merge2548
Landthen_merge2548:
  br label %Landthen_done2546
Landthen_done2546:
  %t87 = phi i1 [ false, %Landthen_check2547 ], [ %t86, %Landthen_merge2548 ]
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L2549, label %L2550  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2549:
  ; [sparrow-http-limits.adb:55:16]
  ; CALL Delete
  ; apply Delete (procedure)
  call void @sparrow__http__limits__bucket_maps__core__delete_s3222681567(ptr %sparrow__http__limits__shard__buckets_s0, ptr %oldest_s13218)
  %t93 = getelementptr i8, ptr %sparrow__http__limits__shard__buckets_s0, i64 0  ; field
  %t94 = load i32, ptr %t93  ; .Limit
  %t95 = icmp eq i32 %t94, 2147483647
  br i1 %t95, label %L2552, label %L2551, !prof !1
L2551:
  br label %L2535  ; discriminant check failed
L2552:
  br label %L2542
L2550:
  br label %L2542
  ; -- END IF
L2542:
  ret void
}


; ============================================================
; FUNCTION Refilled (nested)
  ; [sparrow-http-limits.adb:36:10]
; ============================================================
define internal double @refilled_s13214(ptr %__parent_frame, ptr nonnull readonly nocapture dereferenceable(16) %p0) inlinehint {
entry:
  %__frame.rate_s13148 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.now_s13210 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.full_s13211 = getelementptr i8, ptr %__parent_frame, i64 24
  %t5 = getelementptr i8, ptr %__parent_frame, i64 32  ; the protected object
  %__po = load ptr, ptr %t5
  %t6 = getelementptr i8, ptr %__parent_frame, i64 40
  %__po_level = load i32, ptr %t6
  %sparrow__http__limits__shard__buckets_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %item_s13215 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-limits.adb:37:23]
  ; RETURN from Refilled
  %t8 = load double, ptr %__frame.full_s13211
  %t10 = getelementptr i8, ptr %item_s13215, i64 0  ; field
  %t11 = load double, ptr %t10  ; .Tokens
  %t12 = load double, ptr %__frame.rate_s13148
  ; apply LONG_FLOAT (type conversion)
  %t13 = load i64, ptr %__frame.now_s13210
  %t15 = getelementptr i8, ptr %item_s13215, i64 8  ; field
  %t16 = load i64, ptr %t15  ; .Updated
  %t18 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t13, i64 %t16)
  %t19 = extractvalue {i64, i1} %t18, 0
  %t20 = extractvalue {i64, i1} %t18, 1
  br i1 %t20, label %L2555, label %L2556, !prof !0
L2555:
  br label %L2557
L2557:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; arithmetic overflow
  unreachable
L2556:
  %t22 = sitofp i64 %t19 to double  ; fixed>float
  %t23 = fadd double 0.0, 0x3EE4F8B588E368F1  ; SMALL=1e-05
  %t24 = fmul double %t22, %t23  ; mantissa* SMALL
  %t25 = fmul double %t12, %t24
  %t26 = fadd double %t11, %t25
  %t27 = fcmp olt double %t8, %t26
  %t7 = select i1 %t27, double %t8, double %t26  ; 'MIN
  ret double %t7
}


; ============================================================
; FUNCTION Client_Key
  ; [sparrow-http-limits.adb:85:4]
; ============================================================
define {ptr, ptr} @sparrow__http__limits__client_key_s3234271069(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2559, label %L2558, !prof !1  ; stack extent probe
L2558:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2559
L2559:
  %request_s13221 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-limits.adb:85:88]
  ; RETURN from Client_Key
  ; apply Client_Address (function)
  %t6 = call {ptr, ptr} @sparrow__http__requests__client_address_s3234271069(ptr %request_s13221)
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = sext i32 %a1.first to i64
  %t14 = sext i32 %a1.last to i64
  %t15 = sub i64 %t14, %t13
  %t16 = add i64 %t15, 1
  %t17 = icmp sgt i64 %t13, %t14
  %t18 = select i1 %t17, i64 0, i64 %t16
  %t19 = mul i64 %t18, 1
  %a.block.bytes = add i64 %t19, 8  ; bounds and elements together
  %a.bounds.21 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.22 = getelementptr i8, ptr %a.bounds.21, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.21, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.22, ptr %a.data, i64 %t19, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.22, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.21, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; PROCEDURE Take_From_Shards
  ; [sparrow-http-limits.adb:87:4]
; ============================================================
define void @sparrow__http__limits__take_from_shards_s4026905166(i64 %p0, {ptr, ptr} %p1, double %p2, i32 %p3, ptr nonnull noalias dereferenceable(1) %p4, ptr nonnull noalias dereferenceable(4) %p5) personality ptr @__ada_personality {
entry:
  %context_s13223 = alloca i64
  %key_s13224 = alloca {ptr, ptr}
  %rate_s13225 = alloca double
  %burst_s13226 = alloca i32
  %this__renamed_addr_s13247 = alloca ptr  ; renamed address slot
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t29 = alloca i8  ; copy-in/copy-out temp
  %t32 = alloca i32  ; copy-in/copy-out temp
  %t58 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2561, label %L2560, !prof !1  ; stack extent probe
L2560:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2561
L2561:
  store i64 %p0, ptr %context_s13223
  store {ptr, ptr} %p1, ptr %key_s13224
  store double %p2, ptr %rate_s13225
  store i32 %p3, ptr %burst_s13226
  %allowed_s13227 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %retry_after_s13228 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  ; apply To_Shards (function)
  %t5 = load i64, ptr %context_s13223
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t8 = icmp eq ptr %t7, null
  br i1 %t8, label %L2562, label %L2563, !prof !0
L2562:
  br label %L2564
L2564:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L2563:
  store ptr %t7, ptr %this__renamed_addr_s13247
  ; [sparrow-http-limits.adb:98:7]
  ; CALL Take
  ; apply Take (procedure)
  %t10 = load {ptr, ptr}, ptr %key_s13224
  %t11 = load double, ptr %rate_s13225
  %t12 = load i32, ptr %burst_s13226
  %t13 = load ptr, ptr %this__renamed_addr_s13247  ; renamed address
  %t14 = getelementptr i8, ptr %t13, i64 0  ; field
  %t15 = load i32, ptr %t14  ; .Max_Keys
  %t18 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t15, i32 16)
  %t19 = extractvalue {i32, i1} %t18, 0
  %t20 = extractvalue {i32, i1} %t18, 1
  br i1 %t20, label %L2565, label %L2566, !prof !0
L2565:
  br label %L2564  ; arithmetic overflow
L2566:
  %t21 = add i32 0, 1
  %t23 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t19, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L2567, label %L2568, !prof !0
L2567:
  br label %L2564  ; arithmetic overflow
L2568:
  %t27 = sdiv i32 %t24, 16
  %t30 = load i8, ptr %allowed_s13227
  store i8 %t30, ptr %t29  ; copy-in
  %t33 = load i32, ptr %retry_after_s13228
  store i32 %t33, ptr %t32  ; copy-in
  %t34 = load i1, ptr @sparrow__http__limits__shard__take_s4224097211.elab  ; access-before-elaboration flag of Take
  br i1 %t34, label %L2570, label %L2569, !prof !1
L2569:
  br label %L2571
L2571:
  %t35 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t35)  ; subprogram body not yet elaborated
  unreachable
L2570:
  %t36 = load ptr, ptr %this__renamed_addr_s13247  ; renamed address
  %t37 = getelementptr i8, ptr %t36, i64 8  ; field
  ; apply NATURAL (type conversion)
  ; apply Hash (function)
  %t38 = load {ptr, ptr}, ptr %key_s13224
  %t39 = call i32 @sparrow__strings__hash_s2236311633({ptr, ptr} %t38)
  %t41 = urem i32 %t39, 16
  %t44 = zext i32 %t41 to i64
  %t45 = sext i32 0 to i64
  %t46 = sext i32 2147483647 to i64
  %t47 = icmp sge i64 %t44, %t45
  %t48 = icmp sle i64 %t44, %t46
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L2573, label %L2572, !prof !1
L2572:
  br label %L2564  ; bound check
L2573:
  %index.below.first = icmp slt i32 %t41, 0
  %index.above.last = icmp sgt i32 %t41, 15
  %t52 = or i1 %index.below.first, %index.above.last
  br i1 %t52, label %L2574, label %L2575, !prof !0
L2574:
  br label %L2564  ; index check failed
L2575:
  %t53 = zext i32 %t41 to i64
  %a.elt.addr = getelementptr inbounds [64 x i8], ptr %t37, i64 %t53  ; &A (I) (composite component)
  %t55 = add i32 1, 0  ; static level of the master in hand
  %t56 = getelementptr i8, ptr %a.elt.addr, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t55, ptr %t56 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %a.elt.addr)
  %t57 = call ptr @__ada_master_current()
  store ptr %t57, ptr %t58
  br label %L2577
L2579:
  %t59 = load ptr, ptr %t58
  call void @__ada_master_unwind(ptr %t59)
  br label %L2578
L2577:
  invoke void @sparrow__http__limits__shard__take_s4224097211(ptr %a.elt.addr, {ptr, ptr} %t10, double %t11, i32 %t12, i32 %t27, ptr %t29, ptr %t32)
          to label %L2581 unwind label %L2580
L2581:
  %t60 = load i8, ptr %t29  ; copy-out
  %t63 = sext i8 %t60 to i32
  %t64 = icmp sge i32 %t63, 0
  %t65 = icmp sle i32 %t63, 1
  %t66 = and i1 %t64, %t65
  br i1 %t66, label %L2583, label %L2582, !prof !1
L2582:
  %t67 = ptrtoint ptr @__exc.constraint_error to i64
  %t68 = inttoptr i64 %t67 to ptr
  store ptr %t68, ptr @__current_exception  ; bound check
  %t69 = load ptr, ptr @__pending_detail
  store ptr %t69, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2579
L2583:
  store i8 %t60, ptr %allowed_s13227  ; OUT param copy-back
  %t70 = load i32, ptr %t32  ; copy-out
  %t73 = icmp sge i32 %t70, 0
  %t74 = icmp sle i32 %t70, 2147483647
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L2585, label %L2584, !prof !1
L2584:
  %t76 = ptrtoint ptr @__exc.constraint_error to i64
  %t77 = inttoptr i64 %t76 to ptr
  store ptr %t77, ptr @__current_exception  ; bound check
  %t78 = load ptr, ptr @__pending_detail
  store ptr %t78, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2579
L2585:
  store i32 %t70, ptr %retry_after_s13228  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr %a.elt.addr)
  br label %L2576
L2580:
  %t79 = landingpad { ptr, i32 }
          cleanup
  br label %L2579
L2578:
  call void @__ada_prot_unlock(ptr %a.elt.addr)
  call void @__ada_reraise()
  unreachable
L2576:
  ret void
}


; ============================================================
; FUNCTION Memory_Buckets
  ; [sparrow-http-limits.adb:102:4]
; ============================================================
define ptr @sparrow__http__limits__memory_buckets_s2577317096(i32 %p0) {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %max_keys_s13249 = alloca i32
  %shards_s13250 = alloca ptr, align 8
  %t7 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_46
  %t8 = load i64, ptr @__rt_cbnd_46
  store i64 %t8, ptr %t7
  %t28 = alloca i32
  %t34 = alloca i64  ; element index
  %t51 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2587, label %L2586, !prof !1  ; stack extent probe
L2586:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2587
L2587:
  store i32 %p0, ptr %max_keys_s13249
  ; [sparrow-http-limits.adb:103:7]
  ; CONST Shards : ptr
  %t5 = load i32, ptr %max_keys_s13249
  %t6 = sext i32 %t5 to i64
  store i64 %t6, ptr @__rt_cbnd_46
  store i64 %t6, ptr %t7
  %t10 = add i64 1032, 16  ; collection node
  %t11 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__ptr_bucket_shards, i64 %t10)  ; collection pool
  call void @__ada_chain_link (ptr @sparrow__http__limits__ptr_bucket_shards__collection, ptr %t11)
  %t13 = getelementptr i8, ptr %t11, i64 16
  call void @llvm.memset.p0.i64(ptr %t13, i8 0, i64 1032, i1 false)  ; access subcomponents = null
  %t14 = load i64, ptr %t7
  %t15 = trunc i64 %t14 to i32
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L2589, label %L2588, !prof !1
L2588:
  br label %L2590
L2590:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L2589:
  %t22 = getelementptr i8, ptr %t13, i64 0  ; field
  store i32 %t15, ptr %t22  ; .Max_Keys
  %t25 = icmp sgt i32 0, 15
  br i1 %t25, label %L2591, label %L2592
L2592:
  br label %L2591
L2591:
  %t26 = getelementptr i8, ptr %t13, i64 0  ; field
  %t27 = load i32, ptr %t26  ; .Max_Keys
  store i32 %t27, ptr %t28
  %t29 = getelementptr i8, ptr %t13, i64 0  ; Max_Keys disc bind
  %t32 = getelementptr i8, ptr %t13, i64 8  ; Shards
  %t36 = icmp uge i64 0, 16
  br i1 %t36, label %L2596, label %L2593, !prof !5  ; -> loop.exit / loop.init
L2593:
  store i64 0, ptr %t34
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2594
L2594:
  %t38 = load i64, ptr %t34
  %t39 = mul i64 %t38, 64
  %t40 = getelementptr i8, ptr %t32, i64 %t39
  call void @__ada_prot_init(ptr %t40, ptr null, ptr null)
  %t41 = getelementptr i8, ptr %t40, i64 48  ; Buckets
  %t45 = icmp sge i32 2147483647, 0
  %t46 = icmp sle i32 2147483647, 2147483647
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L2598, label %L2597, !prof !1
L2597:
  br label %L2590  ; bound check
L2598:
  %t48 = getelementptr i8, ptr %t41, i64 0  ; field
  store i32 2147483647, ptr %t48  ; .Limit
  %t49 = getelementptr i8, ptr %t41, i64 0  ; field
  %t50 = load i32, ptr %t49  ; .Limit
  store i32 %t50, ptr %t51
  %t52 = getelementptr i8, ptr %t41, i64 0  ; Limit disc bind
  %t53 = getelementptr i8, ptr %t41, i64 4  ; Guard
  call void @llvm.memset.p0.i64(ptr %t53, i8 0, i64 12, i1 false)  ; access subcomponents default to null
  br label %L2595
L2595:
  %t55 = add nuw i64 %t38, 1
  store i64 %t55, ptr %t34
  %t56 = icmp ult i64 %t55, 16
  br i1 %t56, label %L2594, label %L2596
L2596:
  call void @sparrow__http__limits__bucket_shards.initialize(ptr %t13)
  store ptr %t13, ptr %shards_s13250
  ; [sparrow-http-limits.adb:105:7]
  ; RETURN from Memory_Buckets
  %t58 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__stores__bucket_store_access, i64 24)  ; collection pool
  %t59 = getelementptr i8, ptr %t58, i64 0  ; field
  %t61 = load ptr, ptr %shards_s13250
  %t62 = icmp eq ptr %t61, null
  br i1 %t62, label %L2599, label %L2600, !prof !0
L2599:
  br label %L2590  ; access check (null dereference)
L2600:
  %t60 = ptrtoint ptr %t61 to i64  ; 'ADDRESS (component)
  store i64 %t60, ptr %t59
  %t63 = getelementptr i8, ptr %t58, i64 8  ; field
  %t64 = getelementptr i8, ptr @sparrow__http__limits__take_from_shards_s4026905166.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  store {ptr, ptr} %fat, ptr %t63
  %t67 = add i32 0, 0  ; static level
  %t68 = add i32 0, 0  ; static level
  %t69 = icmp sgt i32 %t67, %t68
  br i1 %t69, label %L2601, label %L2602, !prof !0
L2601:
  br label %L2603
L2603:
  %t70 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t70)  ; accessibility check
  unreachable
L2602:
  ret ptr %t58
}


; ============================================================
; FUNCTION Per_Key
  ; [sparrow-http-limits.adb:108:4]
; ============================================================
define i288 @sparrow__http__limits__per_key_s4243197578(double %p0, i32 %p1, {ptr, ptr} %p2, i32 %p3, ptr %p4) inlinehint {
entry:
  %rate_s13251 = alloca double
  %burst_s13252 = alloca i32
  %key_s13253 = alloca {ptr, ptr}
  %max_keys_s13254 = alloca i32
  %store_s13255 = alloca ptr
  %t5 = alloca [36 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2605, label %L2604, !prof !1  ; stack extent probe
L2604:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2605
L2605:
  store double %p0, ptr %rate_s13251
  store i32 %p1, ptr %burst_s13252
  store {ptr, ptr} %p2, ptr %key_s13253
  store i32 %p3, ptr %max_keys_s13254
  store ptr %p4, ptr %store_s13255
  ; [sparrow-http-limits.adb:115:7]
  ; RETURN from Per_Key
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t7 = load double, ptr %rate_s13251
  store double %t7, ptr %t6
  %t8 = getelementptr i8, ptr %t5, i64 8  ; field
  %t9 = load i32, ptr %burst_s13252
  store i32 %t9, ptr %t8
  %t10 = getelementptr i8, ptr %t5, i64 12  ; field
  %t11 = load {ptr, ptr}, ptr %key_s13253
  store {ptr, ptr} %t11, ptr %t10
  %t12 = getelementptr i8, ptr %t5, i64 28  ; field
  ; [sparrow-http-limits.adb:118:18]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t13 = load ptr, ptr %store_s13255
  %t14 = inttoptr i64 0 to ptr
  %t15 = icmp eq ptr %t13, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L2607, label %L2608  ; IF expression condition
L2607:
  ; apply Memory_Buckets (function)
  %t18 = load i32, ptr %max_keys_s13254
  %t19 = call ptr @sparrow__http__limits__memory_buckets_s2577317096(i32 %t18)
  br label %L2609
L2609:
  br label %L2606
L2608:
  %t20 = load ptr, ptr %store_s13255
  br label %L2610
L2610:
  br label %L2606
L2606:
  %t21 = phi ptr [ %t19, %L2609 ], [ %t20, %L2610 ]
  store ptr %t21, ptr %t12
  %t22 = load i288, ptr %t5, align 1  ; the result travels in registers
  ret i288 %t22
}


; ============================================================
; FUNCTION Per_Client
  ; [sparrow-http-limits.adb:120:4]
; ============================================================
define i288 @sparrow__http__limits__per_client_s2777300329(double %p0, i32 %p1, i32 %p2, ptr %p3) inlinehint {
entry:
  %rate_s13256 = alloca double
  %burst_s13257 = alloca i32
  %max_keys_s13258 = alloca i32
  %store_s13259 = alloca ptr
  %t16 = alloca i288, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2612, label %L2611, !prof !1  ; stack extent probe
L2611:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2612
L2612:
  store double %p0, ptr %rate_s13256
  store i32 %p1, ptr %burst_s13257
  store i32 %p2, ptr %max_keys_s13258
  store ptr %p3, ptr %store_s13259
  ; [sparrow-http-limits.adb:126:15]
  ; RETURN from Per_Client
  ; apply Per_Key (function)
  %t5 = load double, ptr %rate_s13256
  %t6 = load i32, ptr %burst_s13257
  %t7 = getelementptr i8, ptr @sparrow__http__limits__client_key_s3234271069.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t11 = icmp eq ptr %a.data, null
  br i1 %t11, label %L2613, label %L2614, !prof !0
L2613:
  br label %L2615
L2615:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; access check (null exclusion)
  unreachable
L2614:
  %t13 = load i32, ptr %max_keys_s13258
  %t14 = load ptr, ptr %store_s13259
  %t15 = call i288 @sparrow__http__limits__per_key_s4243197578(double %t5, i32 %t6, {ptr, ptr} %fat, i32 %t13, ptr %t14)
  store i288 %t15, ptr %t16, align 8
  %t17 = load i288, ptr %t16, align 1  ; the result travels in registers
  ret i288 %t17
}


; ============================================================
; PROCEDURE Take
  ; [sparrow-http-limits.adb:128:4]
; ============================================================
define void @sparrow__http__limits__take_s2512918403(ptr nonnull readonly nocapture dereferenceable(36) %p0, {ptr, ptr} %p1, ptr nonnull noalias dereferenceable(1) %p2, ptr nonnull noalias dereferenceable(4) %p3) {
entry:
  %key_s13261 = alloca {ptr, ptr}
  %t28 = alloca i8  ; copy-in/copy-out temp
  %t31 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2617, label %L2616, !prof !1  ; stack extent probe
L2616:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2617
L2617:
  %this_s13260 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s13261
  %allowed_s13262 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %retry_after_s13263 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-http-limits.adb:130:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s13260, i64 28  ; field
  %t7 = load ptr, ptr %t6  ; .Store
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp eq ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L2619, label %L2620  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2619:
  ; [sparrow-http-limits.adb:131:10]
  ; RAISE program_error
  %t12 = getelementptr [43 x i8], ptr @.str1, i64 0, i64 0
  store ptr %t12, ptr @__pending_detail  ; the next raise's message
  %t13 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t13)  ; raise statement
  unreachable
L2620:
  br label %L2618
  ; -- END IF
L2618:
  ; [sparrow-http-limits.adb:133:7]
  ; CALL Take
  ; apply Take (procedure)
  %t15 = getelementptr i8, ptr %this_s13260, i64 28  ; field
  %t16 = load ptr, ptr %t15  ; .Store
  %t18 = icmp eq ptr %t16, null
  br i1 %t18, label %L2621, label %L2622, !prof !0
L2621:
  br label %L2623
L2623:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; access check (null dereference)
  unreachable
L2622:
  %t20 = load {ptr, ptr}, ptr %key_s13261
  %t22 = getelementptr i8, ptr %this_s13260, i64 0  ; field
  %t23 = load double, ptr %t22  ; .Rate
  %t25 = getelementptr i8, ptr %this_s13260, i64 8  ; field
  %t26 = load i32, ptr %t25  ; .Burst
  %t29 = load i8, ptr %allowed_s13262
  store i8 %t29, ptr %t28  ; copy-in
  %t32 = load i32, ptr %retry_after_s13263
  store i32 %t32, ptr %t31  ; copy-in
  call void @sparrow__stores__take_s3819917755(ptr %t16, {ptr, ptr} %t20, double %t23, i32 %t26, ptr %t28, ptr %t31)
  %t33 = load i8, ptr %t28  ; copy-out
  %t36 = sext i8 %t33 to i32
  %t37 = icmp sge i32 %t36, 0
  %t38 = icmp sle i32 %t36, 1
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L2625, label %L2624, !prof !1
L2624:
  br label %L2623  ; bound check
L2625:
  store i8 %t33, ptr %allowed_s13262  ; OUT param copy-back
  %t40 = load i32, ptr %t31  ; copy-out
  %t43 = icmp sge i32 %t40, 0
  %t44 = icmp sle i32 %t40, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L2627, label %L2626, !prof !1
L2626:
  br label %L2623  ; bound check
L2627:
  store i32 %t40, ptr %retry_after_s13263  ; OUT param copy-back
  ret void
}


; ============================================================
; PROCEDURE Check
  ; [sparrow-http-limits.adb:136:4]
; ============================================================
define void @sparrow__http__limits__check_s3576732732(ptr nonnull readonly nocapture dereferenceable(36) %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2, ptr nonnull noalias dereferenceable(1) %p3) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %key_s13268 = alloca {ptr, ptr}
  %retry_after_s13269 = alloca i32
  %t48 = alloca i1  ; whether the elements agree
  %t61 = alloca i8  ; copy-in/copy-out temp
  %t64 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2629, label %L2628, !prof !1  ; stack extent probe
L2628:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2629
L2629:
  %this_s13264 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %request_s13265 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s13266 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %allowed_s13267 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-limits.adb:138:7]
  ; CONST Key : {ptr, ptr}
  %t8 = getelementptr i8, ptr %this_s13264, i64 12  ; field
  %t9 = load {ptr, ptr}, ptr %t8  ; .Key
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %t12 = icmp eq ptr %a.data, null
  br i1 %t12, label %L2630, label %L2631, !prof !0
L2630:
  br label %L2632
L2632:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; access check (null dereference)
  unreachable
L2631:
  %t15 = call {ptr, ptr} %a.data(ptr %a.bounds, ptr %request_s13265)
  store {ptr, ptr} %t15, ptr %key_s13268  ; the object IS the result
  ; [sparrow-http-limits.adb:139:7]
  ; VAR Retry_After : i32
  ; [sparrow-http-limits.adb:141:7]
  ; IF statement
  ; -- evaluate condition
  %t16 = load {ptr, ptr}, ptr %key_s13268
  %t17 = getelementptr [0 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds.20 = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %a.bounds.31 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %t36 = sext i32 %a1.first.33 to i64
  %t37 = sext i32 %a1.last.35 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = icmp eq i64 %t30, %t41
  %a.data.43 = extractvalue {ptr, ptr} %t16, 0
  %a.data.44 = extractvalue {ptr, ptr} %fat, 0
  %t45 = icmp eq i64 %t30, 0
  %t46 = icmp eq i64 %t41, 0
  %t47 = and i1 %t45, %t46
  store i1 %t42, ptr %t48
  br i1 %t42, label %L2634, label %L2635
L2634:
  %t49 = call i32 @memcmp (ptr %a.data.43, ptr %a.data.44, i64 %t30)
  %t50 = icmp eq i32 %t49, 0
  store i1 %t50, ptr %t48
  br label %L2635
L2635:
  %t51 = load i1, ptr %t48
  %t52 = or i1 %t47, %t51
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L2636, label %L2637  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2636:
  ; [sparrow-http-limits.adb:142:10]
  ; ASSIGN Allowed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %allowed_s13267  ; assignment
  ; [sparrow-http-limits.adb:143:10]
  ; RETURN from Check
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L2637:
  br label %L2633
  ; -- END IF
L2633:
  ; [sparrow-http-limits.adb:145:7]
  ; CALL Take
  ; apply Take (procedure)
  %t59 = load {ptr, ptr}, ptr %key_s13268
  %t62 = load i8, ptr %allowed_s13267
  store i8 %t62, ptr %t61  ; copy-in
  %t65 = load i32, ptr %retry_after_s13269
  store i32 %t65, ptr %t64  ; copy-in
  call void @sparrow__http__limits__take_s2512918403(ptr %this_s13264, {ptr, ptr} %t59, ptr %t61, ptr %t64)
  %t66 = load i8, ptr %t61  ; copy-out
  %t69 = sext i8 %t66 to i32
  %t70 = icmp sge i32 %t69, 0
  %t71 = icmp sle i32 %t69, 1
  %t72 = and i1 %t70, %t71
  br i1 %t72, label %L2639, label %L2638, !prof !1
L2638:
  br label %L2632  ; bound check
L2639:
  store i8 %t66, ptr %allowed_s13267  ; OUT param copy-back
  %t73 = load i32, ptr %t64  ; copy-out
  %t76 = icmp sge i32 %t73, 0
  %t77 = icmp sle i32 %t73, 2147483647
  %t78 = and i1 %t76, %t77
  br i1 %t78, label %L2641, label %L2640, !prof !1
L2640:
  br label %L2632  ; bound check
L2641:
  store i32 %t73, ptr %retry_after_s13269  ; OUT param copy-back
  ; [sparrow-http-limits.adb:146:7]
  ; IF statement
  ; -- evaluate condition
  %t79 = load i8, ptr %allowed_s13267
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br i1 %t83, label %L2643, label %L2644  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2643:
  ; [sparrow-http-limits.adb:147:10]
  ; CALL Add
  ; apply Add (procedure)
  %t85 = add i32 0, 1
  call void @sparrow__metrics__add_s3350884508(ptr @sparrow__http__limits__refused, i32 %t85)
  ; [sparrow-http-limits.adb:148:10]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t87 = getelementptr [11 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %t87, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr @.bnd2, 1
  ; apply Image (function)
  %t90 = load i32, ptr %retry_after_s13269
  %t91 = call {ptr, ptr} @sparrow__strings__image_s4000210170(i32 %t90)
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s13266, {ptr, ptr} %fat.89, {ptr, ptr} %t91)
  ; [sparrow-http-limits.adb:149:10]
  ; CALL Send
  ; apply Send (procedure)
  %t94 = getelementptr [34 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.95 = insertvalue {ptr, ptr} undef, ptr %t94, 0
  %fat.96 = insertvalue {ptr, ptr} %fat.data.95, ptr @.bnd3, 1
  %t97 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  call void @sparrow__http__responses__send_s3223637838(ptr %response_s13266, i16 429, {ptr, ptr} %fat.96, {ptr, ptr} %t97)
  br label %L2642
L2644:
  br label %L2642
  ; -- END IF
L2642:
  %ss.mark.held.98 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.98)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Answer
  ; [sparrow-http-limits.adb:153:4]
; ============================================================
define void @sparrow__http__limits__answer_s2939092692(ptr nonnull readonly dereferenceable(76) %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  %allowed_s13274 = alloca i8, align 4
  %t10 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2646, label %L2645, !prof !1  ; stack extent probe
L2645:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2646
L2646:
  %this_s13271 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %request_s13272 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s13273 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-limits.adb:154:7]
  ; VAR Allowed : i8
  ; [sparrow-http-limits.adb:156:7]
  ; CALL Check
  ; apply Check (procedure)
  %t6 = getelementptr i8, ptr %this_s13271, i64 0  ; field
  %t11 = load i8, ptr %allowed_s13274
  store i8 %t11, ptr %t10  ; copy-in
  call void @sparrow__http__limits__check_s3576732732(ptr %t6, ptr %request_s13272, ptr %response_s13273, ptr %t10)
  %t12 = load i8, ptr %t10  ; copy-out
  %t15 = sext i8 %t12 to i32
  %t16 = icmp sge i32 %t15, 0
  %t17 = icmp sle i32 %t15, 1
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L2648, label %L2647, !prof !1
L2647:
  br label %L2649
L2649:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; bound check
  unreachable
L2648:
  store i8 %t12, ptr %allowed_s13274  ; OUT param copy-back
  ; [sparrow-http-limits.adb:157:7]
  ; IF statement
  ; -- evaluate condition
  %t20 = load i8, ptr %allowed_s13274
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L2651, label %L2652  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2651:
  ; [sparrow-http-limits.adb:158:10]
  ; CALL Handle
  ; apply Handle (procedure)
  %t23 = getelementptr i8, ptr %this_s13271, i64 36  ; field
  call void @sparrow__http__routers__handle_s4241686456(ptr %t23, ptr %request_s13272, ptr %response_s13273)
  br label %L2650
L2652:
  br label %L2650
  ; -- END IF
L2650:
  ret void
}


; ============================================================
; FUNCTION Route
  ; [sparrow-http-routers.adb:24:7]
; ============================================================
define i320 @sparrow__http__limits__limited_routes__route_s2775980855(ptr nonnull readonly nocapture dereferenceable(76) %p0) {
entry:
  %copy_s13286 = alloca ptr, align 8
  %t9 = alloca [40 x i8]  ; record aggregate
  %this_s13285 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:25:10]
  ; CONST Copy : ptr
  %t6 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__limits__limited_routes__ptr_state, i64 76)  ; collection pool
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %this_s13285, i64 76, i1 false)
  store ptr %t6, ptr %copy_s13286
  ; [sparrow-http-routers.adb:27:10]
  ; RETURN from Route
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t11 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t11, ptr %t10
  %t12 = getelementptr i8, ptr %t9, i64 16  ; field
  %t13 = getelementptr i8, ptr @sparrow__http__limits__limited_routes__run_s3868996537.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  store {ptr, ptr} %fat, ptr %t12
  %t16 = getelementptr i8, ptr %t9, i64 32  ; field
  %t18 = load ptr, ptr %copy_s13286
  %t19 = icmp eq ptr %t18, null
  br i1 %t19, label %L2655, label %L2656, !prof !0
L2655:
  br label %L2657
L2657:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; access check (null dereference)
  unreachable
L2656:
  %t17 = ptrtoint ptr %t18 to i64  ; 'ADDRESS (component)
  store i64 %t17, ptr %t16
  %t21 = load i320, ptr %t9, align 1  ; the result travels in registers
  ret i320 %t21
}


; ============================================================
; PROCEDURE Run
  ; [sparrow-http-routers.adb:30:7]
; ============================================================
define void @sparrow__http__limits__limited_routes__run_s3868996537(i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  %context_s13287 = alloca i64
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2659, label %L2658, !prof !1  ; stack extent probe
L2658:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2659
L2659:
  store i64 %p0, ptr %context_s13287
  %request_s13288 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s13289 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:31:10]
  ; CALL Answer
  ; apply Answer (procedure)
  ; apply To_State (function)
  %t5 = load i64, ptr %context_s13287
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L2660, label %L2661, !prof !0
L2660:
  br label %L2662
L2662:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L2661:
  call void @sparrow__http__limits__answer_s2939092692(ptr %t7, ptr %request_s13288, ptr %response_s13289)
  ret void
}


; Package body elaboration
define void @sparrow__http__limits__limited_routes___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__limits__limited_routes__route_s2775980855.elab  ; Route body elaborated
  store i1 true, ptr @sparrow__http__limits__limited_routes__run_s3868996537.elab  ; Run body elaborated
  store i1 true, ptr @sparrow__http__limits__limited_routes.elab  ; Limited_Routes body elaborated
  ret void
}


; ============================================================
; FUNCTION Wrap
  ; [sparrow-http-limits.adb:164:4]
; ============================================================
define i320 @sparrow__http__limits__wrap_s3544586623(ptr nonnull readonly nocapture dereferenceable(36) %p0, ptr nonnull readonly nocapture dereferenceable(40) %p1) inlinehint {
entry:
  %t5 = alloca [76 x i8]  ; record aggregate
  %t11 = alloca i320, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2666, label %L2665, !prof !1  ; stack extent probe
L2665:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2666
L2666:
  %this_s13290 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %action_s13291 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-limits.adb:165:28]
  ; RETURN from Wrap
  ; apply Route (function)
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t6, ptr %this_s13290, i64 36, i1 false)
  %t8 = getelementptr i8, ptr %t5, i64 36  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t8, ptr %action_s13291, i64 40, i1 false)
  %t10 = call i320 @sparrow__http__limits__limited_routes__route_s2775980855(ptr %t5)
  store i320 %t10, ptr %t11, align 8
  %t12 = load i320, ptr %t11, align 1  ; the result travels in registers
  ret i320 %t12
}


; ============================================================
; FUNCTION Wrap
  ; [sparrow-http-limits.adb:167:4]
; ============================================================
define i320 @sparrow__http__limits__wrap_s2214659569(ptr nonnull readonly nocapture dereferenceable(36) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %action_s13293 = alloca {ptr, ptr}
  %t6 = alloca [40 x i8]  ; record aggregate
  %t14 = alloca i320, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2668, label %L2667, !prof !1  ; stack extent probe
L2667:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2668
L2668:
  %this_s13292 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %action_s13293
  ; [sparrow-http-limits.adb:168:12]
  ; RETURN from Wrap
  ; apply Wrap (function)
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %action_s13293
  store {ptr, ptr} %t8, ptr %t7
  %t9 = getelementptr i8, ptr %t6, i64 16  ; field
  %t10 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t10, ptr %t9
  %t11 = getelementptr i8, ptr %t6, i64 32  ; field
  store i64 0, ptr %t11
  %t13 = call i320 @sparrow__http__limits__wrap_s3544586623(ptr %this_s13292, ptr %t6)
  store i320 %t13, ptr %t14, align 8
  %t15 = load i320, ptr %t14, align 1  ; the result travels in registers
  ret i320 %t15
}


; Package body elaboration
define void @sparrow__http__limits___elab() {
entry:
  %t16 = alloca i32, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2670, label %L2669, !prof !1  ; stack extent probe
L2669:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2670
L2670:
  store i8 0, ptr @sparrow__http__limits__bucket_maps__task_safe_s12572
  call void @sparrow__http__limits__bucket_maps___elab()  ; nested package body
  ; controlled Ptr_Bucket_Shards__COLLECTION
  ; elaborate Refused
  %t7 = getelementptr i8, ptr @sparrow__http__limits__refused, i64 0
  ; apply New_Counter (function)
  %t8 = getelementptr [31 x i8], ptr @.str5, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  %t11 = getelementptr [37 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd5, 1
  %t14 = load {ptr, ptr}, ptr @sparrow__metrics__no_labels
  %t15 = call i32 @sparrow__metrics__new_counter_s3888113420({ptr, ptr} %fat, {ptr, ptr} %fat.13, {ptr, ptr} %t14)
  store i32 %t15, ptr %t16, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t7, ptr %t16, i64 4, i1 false)
  store i1 true, ptr @sparrow__http__limits__shard__take_s4224097211.elab  ; Take body elaborated
  store i1 true, ptr @sparrow__http__limits__memory_buckets_s2577317096.elab  ; Memory_Buckets body elaborated
  store i1 true, ptr @sparrow__http__limits__per_key_s4243197578.elab  ; Per_Key body elaborated
  store i1 true, ptr @sparrow__http__limits__per_client_s2777300329.elab  ; Per_Client body elaborated
  store i1 true, ptr @sparrow__http__limits__take_s2512918403.elab  ; Take body elaborated
  store i1 true, ptr @sparrow__http__limits__check_s3576732732.elab  ; Check body elaborated
  call void @sparrow__http__limits__limited_routes___elab()  ; nested package body
  store i1 true, ptr @sparrow__http__limits__wrap_s3544586623.elab  ; Wrap body elaborated
  store i1 true, ptr @sparrow__http__limits__wrap_s2214659569.elab  ; Wrap body elaborated
  store i1 true, ptr @sparrow__http__limits.elab  ; Limits body elaborated
  ret void
}


define void @sparrow__http__limits___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  store i32 1, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L2671
L2673:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L2672
L2671:
  br label %L2675
L2675:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L2676 [ i32 1, label %L2677 ]
L2677:
  store i32 0, ptr %t1
  br label %L2678
L2678:
  %t8 = call ptr @__ada_chain_detach (ptr @sparrow__http__limits__ptr_bucket_shards__collection)
  %t9 = icmp ne ptr %t8, null
  br i1 %t9, label %L2679, label %L2680
L2679:
  %t10 = getelementptr i8, ptr %t8, i64 16
  invoke void @sparrow__http__limits__bucket_shards.finalize(ptr %t10)
          to label %L2681 unwind label %L2674
L2681:
  br label %L2678
L2680:
  br label %L2675
L2674:
  %t11 = landingpad { ptr, i32 }
          cleanup
  br label %L2673
L2672:
  store i8 1, ptr @__finalize_failed
  br label %L2675
L2676:
  %t12 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L2682, label %L2683, !prof !0
L2682:
  br label %L2684
L2684:
  %t14 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t14)  ; a Finalize propagated an exception
  unreachable
L2683:
  ret void
}

; String constants
@sparrow__http__limits.elab = linkonce_odr global i1 false
@sparrow__http__limits__memory_buckets_s2577317096.elab = linkonce_odr global i1 false
@sparrow__http__limits__per_key_s4243197578.elab = linkonce_odr global i1 false
@sparrow__http__limits__per_client_s2777300329.elab = linkonce_odr global i1 false
@sparrow__http__limits__take_s2512918403.elab = linkonce_odr global i1 false
@sparrow__http__limits__check_s3576732732.elab = linkonce_odr global i1 false
@sparrow__http__limits__wrap_s2214659569.elab = linkonce_odr global i1 false
@sparrow__http__limits__wrap_s3544586623.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__keys__store_s2990097545.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__limits__bucket_maps__keys__element_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__limits__bucket_maps__keys__element_access
@sparrow__http__limits__bucket_maps__keys__copy_s3707480837.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__keys__pointer_s4134151818.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__keys__free_s4119221449.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__keys__policy__fetch_s2449464558.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__keys.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__elements__store_s4130521261.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__limits__bucket_maps__elements__element_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__limits__bucket_maps__elements__element_access
@sparrow__http__limits__bucket_maps__elements__copy_s2471457649.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__elements__pointer_s2440070568.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__elements__free_s3745614618.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__elements__policy__fetch_s2856180362.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__elements.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__has_element_s3570158924.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__has_element_s3828050460.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core___3d_s3489441104.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__tampering_with_cursors_prohibited_s2742487744.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__tampering_with_elements_prohibited_s2742487744.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__empty_s3513639049.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__capacity_s3375685480.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__reserve_capacity_s2172744402.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__length_s3375685480.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__is_empty_s2742487744.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__clear_s2680801627.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__key_s3121013725.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__key_s2400963693.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__element_s3093867488.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__element_s2485532176.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__replace_element_s2703939120.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__query_element_s2931163104.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__update_element_s3321344710.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__constant_reference_s2670022814.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__reference_s4078682797.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__constant_reference_s2599938246.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__reference_s3562117573.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__assign_s3469665729.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__copy_s3037220225.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__move_s3469665729.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__insert_s3672091099.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__insert_s4187239776.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__insert_s2572138968.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__include_s2572138968.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__replace_s2572138968.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__exclude_s2982290019.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__delete_s2982290019.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__delete_s3222681567.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__first_s2611233269.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__next_s3801477537.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__next_s3569651353.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__next_s3815112497.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__next_s3222681567.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__find_s3978473897.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__element_s2752684920.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__contains_s2757883444.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__equivalent_keys_s3261134514.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__equivalent_keys_s3841890474.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__equivalent_keys_s2837363910.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__iterate_s3822454668.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__iterate_s2970992338.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__copy_s3614511375.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__dispose_s3341962273.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__guard__initialize_s3302379233.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__guard__finalize_s3302379233.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__guard__initialize_s4250554248.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__guard__finalize_s4250554248.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__guard.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__guard__joint_s3810552970.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__initialize_s3247733943.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__adjust_s3247733943.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__finalize_s3247733943.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__new_data_s3847215387.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__limits__bucket_maps__core__table__shared_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__limits__bucket_maps__core__table__shared_access
@sparrow__http__limits__bucket_maps__core__table__lock_s4167643390.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__slot_s3264575279.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__buckets_s2322600424.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__length_s2322600424.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__counts_s2575174321.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__first_s3502384298.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__next_s4241558549.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__resize_s2714936982.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__reserve_s2714936982.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__ready_s3025334830.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__link_s3217539546.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__unlink_s3217539546.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__remove_s3217539546.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__clear_s3170214075.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__assign_s2267642585.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__move_s2267642585.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__search.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__limits__bucket_maps__core__table__bucket_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__limits__bucket_maps__core__table__bucket_access
@__ada_pool.sparrow__http__limits__bucket_maps__core__table__node_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__limits__bucket_maps__core__table__node_access
@sparrow__http__limits__bucket_maps__core__table__release_s3170214075.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__table__clone_s2267642585.elab = linkonce_odr global i1 false
@__rt_cbnd_1 = internal global i64 zeroinitializer
@__ada_pool.ada__containers__balanced_trees__lock_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of ada__containers__balanced_trees__lock_access
@sparrow__http__limits__bucket_maps__core__first_s3017452418.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__next_s4035428456.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__data_s3049623695.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__lock_s3845938814.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__lock_s3919971034.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__key_of_s2218471898.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__element_of_s2579531981.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__equivalent_s3547704765.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__search__find_s2705207128.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__search.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__checked_s4270204692.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__checked_s2447459780.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__found_s3361585900.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__make_s2717467466.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__put_s3191461523.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__put_s2397402565.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__matches_s3572905879.elab = linkonce_odr global i1 false
@__rt_cbnd_2 = internal global i64 zeroinitializer
@__rt_cbnd_3 = internal global i64 zeroinitializer
@__rt_cbnd_4 = internal global i64 zeroinitializer
@__rt_cbnd_5 = internal global i64 zeroinitializer
@__rt_cbnd_6 = internal global i64 zeroinitializer
@__rt_cbnd_7 = internal global i64 zeroinitializer
@__rt_cbnd_8 = internal global i64 zeroinitializer
@__rt_cbnd_9 = internal global i64 zeroinitializer
@__rt_cbnd_10 = internal global i64 zeroinitializer
@__rt_cbnd_11 = internal global i64 zeroinitializer
@__rt_cbnd_12 = internal global i64 zeroinitializer
@__rt_cbnd_13 = internal global i64 zeroinitializer
@__rt_cbnd_14 = internal global i64 zeroinitializer
@__rt_cbnd_15 = internal global i64 zeroinitializer
@__rt_cbnd_16 = internal global i64 zeroinitializer
@__rt_cbnd_17 = internal global i64 zeroinitializer
@__rt_cbnd_18 = internal global i64 zeroinitializer
@__rt_cbnd_19 = internal global i64 zeroinitializer
@__rt_cbnd_20 = internal global i64 zeroinitializer
@__rt_cbnd_21 = internal global i64 zeroinitializer
@sparrow__http__limits__bucket_maps__core__fill_s3469665729.elab = linkonce_odr global i1 false
@__rt_cbnd_22 = internal global i64 zeroinitializer
@__rt_cbnd_23 = internal global i64 zeroinitializer
@__rt_cbnd_24 = internal global i64 zeroinitializer
@__rt_cbnd_25 = internal global i64 zeroinitializer
@__rt_cbnd_26 = internal global i64 zeroinitializer
@sparrow__http__limits__bucket_maps__core__add_s3282710931.elab = linkonce_odr global i1 false
@__rt_cbnd_27 = internal global i64 zeroinitializer
@__rt_cbnd_28 = internal global i64 zeroinitializer
@__rt_cbnd_29 = internal global i64 zeroinitializer
@__rt_cbnd_30 = internal global i64 zeroinitializer
@__rt_cbnd_31 = internal global i64 zeroinitializer
@__rt_cbnd_32 = internal global i64 zeroinitializer
@__rt_cbnd_33 = internal global i64 zeroinitializer
@__rt_cbnd_34 = internal global i64 zeroinitializer
@__rt_cbnd_35 = internal global i64 zeroinitializer
@__rt_cbnd_36 = internal global i64 zeroinitializer
@__rt_cbnd_37 = internal global i64 zeroinitializer
@__rt_cbnd_38 = internal global i64 zeroinitializer
@__rt_cbnd_39 = internal global i64 zeroinitializer
@__rt_cbnd_40 = internal global i64 zeroinitializer
@__rt_cbnd_41 = internal global i64 zeroinitializer
@__rt_cbnd_42 = internal global i64 zeroinitializer
@__rt_cbnd_43 = internal global i64 zeroinitializer
@__rt_cbnd_44 = internal global i64 zeroinitializer
@__rt_cbnd_45 = internal global i64 zeroinitializer
@sparrow__http__limits__bucket_maps__empty_map__renamed_addr = linkonce_odr global ptr null  ; renamed address slot
@sparrow__http__limits__bucket_maps__no_element__renamed_addr = linkonce_odr global ptr null  ; renamed address slot
@sparrow__http__limits__bucket_maps__empty_s2348425768.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__copy_s3749677720.elab = linkonce_odr global i1 false
@sparrow__http__limits__bucket_maps__core__task_safe_s12633 = linkonce_odr global i8 0  ; instance formal object binding
@sparrow__http__limits__bucket_maps__core__table__task_safe_s12706 = linkonce_odr global i8 0  ; instance formal object binding
@sparrow__http__limits__bucket_maps__core__table__guard__task_safe_s12715 = linkonce_odr global i8 0  ; instance formal object binding
@sparrow__http__limits__shard__take_s4224097211.elab = linkonce_odr global i1 false
@refilled_s13214.elab = linkonce_odr global i1 false
@make_room_s13216.elab = linkonce_odr global i1 false
@sparrow__http__limits__client_key_s3234271069.elab = linkonce_odr global i1 false
@sparrow__http__limits__take_from_shards_s4026905166.elab = linkonce_odr global i1 false
@__rt_cbnd_46 = internal global i64 zeroinitializer
@__ada_pool.sparrow__http__limits__ptr_bucket_shards = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__limits__ptr_bucket_shards
@__ada_pool.sparrow__stores__bucket_store_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__stores__bucket_store_access
@.str1 = private unnamed_addr constant [43 x i8] c"a limit made without Per_Key or Per_Client\00", align 2
@.str2 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [11 x i8] c"Retry-After", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [34 x i8] c"too many requests: try again later", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@sparrow__http__limits__answer_s2939092692.elab = linkonce_odr global i1 false
@sparrow__http__limits__limited_routes__route_s2775980855.elab = linkonce_odr global i1 false
@sparrow__http__limits__limited_routes__run_s3868996537.elab = linkonce_odr global i1 false
@sparrow__http__limits__limited_routes.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__limits__limited_routes__ptr_state = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__limits__limited_routes__ptr_state
@sparrow__http__limits__bucket_maps__task_safe_s12572 = linkonce_odr global i8 0  ; instance formal object binding
@.str5 = private unnamed_addr constant [31 x i8] c"sparrow_http_rate_limited_total", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 31]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [37 x i8] c"Requests answered 429 by a rate limit", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 37]  ; static bounds for 1 dims

  ; [system.ads:4:1]
  ; CONST MIN_INT : i32
  ; [system.ads:4:28]
  ; CONST MAX_INT : i32
  ; [system.ads:5:1]
  ; CONST MAX_DIGITS : i32
  ; [system.ads:5:25]
  ; CONST MAX_MANTISSA : i32
  ; [system.ads:6:1]
  ; CONST FINE_DELTA : double
  ; [system.ads:6:33]
  ; CONST TICK : double
  ; [system.ads:7:1]
  ; CONST STORAGE_UNIT : i32
  ; [system.ads:7:26]
  ; CONST MEMORY_SIZE : i32
  ; [system.ads:8:1]
  ; CONST SYSTEM_NAME : i8
@system__system_name = linkonce_odr global i8 0
  ; [system.ads:10:1]
  ; [system.ads:11:1]
  ; CONST C_LONG_BITS : i32
  ; [system.ads:14:1]
  ; CONST NULL_ADDRESS : i64
; Spec-only package elaboration
define linkonce_odr void @system___elab() nounwind uwtable {
entry:
  ; elaborate SYSTEM_NAME
  store i8 0, ptr @system__system_name
  ret void
}


; Spec-only package elaboration
define linkonce_odr void @ada___elab() nounwind uwtable {
entry:
  ret void
}

; Protected type: Exclusive_Lock

; ============================================================
; FUNCTION Cursors_Prohibited
  ; [turboada-runtime-legacy.ada:2563:5]
; ============================================================
define linkonce_odr i8 @ada__containers__balanced_trees__cursors_prohibited_s3050149006(ptr %p0) inlinehint {
entry:
  %counts_s1198 = alloca ptr
  store ptr %p0, ptr %counts_s1198
  ; [turboada-runtime-legacy.ada:2563:91]
  ; RETURN from Cursors_Prohibited
  %t5 = load ptr, ptr %counts_s1198
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp ne ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br label %Landthen_check2693
Landthen_check2693:
  br i1 %t9, label %Landthen_right2691, label %Landthen_done2692
Landthen_right2691:
  %t10 = load ptr, ptr %counts_s1198
  %t11 = icmp eq ptr %t10, null
  br i1 %t11, label %L2694, label %L2695, !prof !0
L2694:
  br label %L2696
L2696:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; access check (null dereference)
  unreachable
L2695:
  %t13 = getelementptr i8, ptr %t10, i64 0  ; field
  %t14 = load i32, ptr %t13  ; .Busy
  %t15 = add i32 0, 0
  %t16 = icmp sgt i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Lorelse_check2699
Lorelse_check2699:
  br i1 %t18, label %Lorelse_done2698, label %Lorelse_right2697
Lorelse_right2697:
  %t19 = load ptr, ptr %counts_s1198
  %t20 = icmp eq ptr %t19, null
  br i1 %t20, label %L2700, label %L2701, !prof !0
L2700:
  br label %L2696  ; access check (null dereference)
L2701:
  %t21 = getelementptr i8, ptr %t19, i64 4  ; field
  %t22 = load i32, ptr %t21  ; .Lock
  %t23 = add i32 0, 0
  %t24 = icmp sgt i32 %t22, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Lorelse_merge2702
Lorelse_merge2702:
  br label %Lorelse_done2698
Lorelse_done2698:
  %t27 = phi i1 [ true, %Lorelse_check2699 ], [ %t26, %Lorelse_merge2702 ]
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br label %Landthen_merge2703
Landthen_merge2703:
  br label %Landthen_done2692
Landthen_done2692:
  %t30 = phi i1 [ false, %Landthen_check2693 ], [ %t29, %Landthen_merge2703 ]
  %t31 = zext i1 %t30 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t31
}


; ============================================================
; FUNCTION Elements_Prohibited
  ; [turboada-runtime-legacy.ada:2564:5]
; ============================================================
define linkonce_odr i8 @ada__containers__balanced_trees__elements_prohibited_s3050149006(ptr %p0) inlinehint {
entry:
  %counts_s1200 = alloca ptr
  store ptr %p0, ptr %counts_s1200
  ; [turboada-runtime-legacy.ada:2564:92]
  ; RETURN from Elements_Prohibited
  %t5 = load ptr, ptr %counts_s1200
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp ne ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br label %Landthen_check2708
Landthen_check2708:
  br i1 %t9, label %Landthen_right2706, label %Landthen_done2707
Landthen_right2706:
  %t10 = load ptr, ptr %counts_s1200
  %t11 = icmp eq ptr %t10, null
  br i1 %t11, label %L2709, label %L2710, !prof !0
L2709:
  br label %L2711
L2711:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; access check (null dereference)
  unreachable
L2710:
  %t13 = getelementptr i8, ptr %t10, i64 4  ; field
  %t14 = load i32, ptr %t13  ; .Lock
  %t15 = add i32 0, 0
  %t16 = icmp sgt i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Landthen_merge2712
Landthen_merge2712:
  br label %Landthen_done2707
Landthen_done2707:
  %t19 = phi i1 [ false, %Landthen_check2708 ], [ %t18, %Landthen_merge2712 ]
  %t20 = zext i1 %t19 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t20
}

; Protected object: Serials
@ada__containers__balanced_trees__serials = linkonce_odr global [56 x i8] zeroinitializer, align 8  ; protected object
; Protected type: Object_Lock

; ============================================================
; FUNCTION New_Lock
  ; [turboada-runtime-legacy.ada:2595:5]
; ============================================================
define linkonce_odr ptr @ada__containers__balanced_trees__new_lock_s3148830975(i8 %p0) inlinehint {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %wanted_s1233 = alloca i8
  %t9 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_47
  %t10 = load i64, ptr @__rt_cbnd_47
  store i64 %t10, ptr %t9
  %t24 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2714, label %L2713, !prof !1  ; stack extent probe
L2713:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2714
L2714:
  store i8 %p0, ptr %wanted_s1233
  ; [turboada-runtime-legacy.ada:2595:65]
  ; RETURN from New_Lock
  ; [turboada-runtime-legacy.ada:2595:65]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i8, ptr %wanted_s1233
  %t6 = icmp ne i8 %t5, 0
  br i1 %t6, label %L2716, label %L2717  ; IF expression condition
L2716:
  %t7 = call i32 @ada__containers__balanced_trees__fresh_serial_s2162345698()
  %t8 = sext i32 %t7 to i64
  store i64 %t8, ptr @__rt_cbnd_47
  store i64 %t8, ptr %t9
  %t12 = call ptr @__ada_collection_allocate (ptr @__ada_pool.ada__containers__balanced_trees__lock_access, i64 64)  ; collection bytes
  call void @__ada_prot_init(ptr %t12, ptr null, ptr @__prot.ada__containers__balanced_trees__object_lock.entries)
  %t13 = load i64, ptr %t9
  %t14 = trunc i64 %t13 to i32
  %t17 = icmp sge i32 %t14, 0
  %t18 = icmp sle i32 %t14, 2147483647
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L2719, label %L2718, !prof !1
L2718:
  br label %L2720
L2720:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; bound check
  unreachable
L2719:
  %t21 = getelementptr i8, ptr %t12, i64 48  ; field
  store i32 %t14, ptr %t21  ; .Serial
  %t22 = getelementptr i8, ptr %t12, i64 48  ; field
  %t23 = load i32, ptr %t22  ; .Serial
  store i32 %t23, ptr %t24
  %t25 = getelementptr i8, ptr %t12, i64 48  ; Serial disc bind
  %t27 = getelementptr i8, ptr %t12, i64 52  ; Held default
  store i8 0, ptr %t27
  %t29 = getelementptr i8, ptr %t12, i64 53  ; Open default
  store i8 0, ptr %t29
  %t30 = add i32 0, 0
  %t33 = icmp sge i32 %t30, 0
  %t34 = icmp sle i32 %t30, 2147483647
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L2722, label %L2721, !prof !1
L2721:
  br label %L2720  ; bound check
L2722:
  %t36 = getelementptr i8, ptr %t12, i64 54  ; Sharers default
  store i32 %t30, ptr %t36
  br label %L2723
L2723:
  br label %L2715
L2717:
  %t37 = inttoptr i64 0 to ptr
  br label %L2724
L2724:
  br label %L2715
L2715:
  %t38 = phi ptr [ %t12, %L2723 ], [ %t37, %L2724 ]
  ret ptr %t38
}


; ============================================================
; FUNCTION Lower
  ; [turboada-runtime-legacy.ada:4768:3]
; ============================================================
; FUNCTION Upper
  ; [turboada-runtime-legacy.ada:4770:3]
; ============================================================
; PROCEDURE Release
  ; [turboada-runtime-legacy.ada:4781:5]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4786:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4790:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4794:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4798:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4802:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4807:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4880:5]
; ============================================================
define linkonce_odr void @ada__containers__balanced_trees__initialize_s2860078277(ptr nonnull noalias nocapture dereferenceable(9) %p0) {
entry:
  %object_s7487 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:4882:9]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %object_s7487, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Counts
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp eq ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L2900, label %L2901  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2900:
  ; [turboada-runtime-legacy.ada:4882:38]
  ; RETURN from Initialize
  ret void
L2901:
  br label %L2899
  ; -- END IF
L2899:
  ; [turboada-runtime-legacy.ada:4883:9]
  ; IF statement
  ; -- evaluate condition
  %t13 = getelementptr i8, ptr %object_s7487, i64 8  ; field
  %t14 = load i8, ptr %t13  ; .Locking
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L2903, label %L2904  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2903:
  ; [turboada-runtime-legacy.ada:4883:32]
  ; ASSIGN .Lock :=
  %t17 = getelementptr i8, ptr %object_s7487, i64 0  ; field
  %t18 = load ptr, ptr %t17  ; .Counts
  %t19 = icmp eq ptr %t18, null
  br i1 %t19, label %L2905, label %L2906, !prof !0
L2905:
  br label %L2907
L2907:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; access check (null dereference)
  unreachable
L2906:
  %t21 = getelementptr i8, ptr %t18, i64 4  ; field
  %t23 = getelementptr i8, ptr %object_s7487, i64 0  ; field
  %t24 = load ptr, ptr %t23  ; .Counts
  %t25 = icmp eq ptr %t24, null
  br i1 %t25, label %L2908, label %L2909, !prof !0
L2908:
  br label %L2907  ; access check (null dereference)
L2909:
  %t26 = getelementptr i8, ptr %t24, i64 4  ; field
  %t27 = load i32, ptr %t26  ; .Lock
  %t28 = add i32 0, 1
  %t30 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t27, i32 %t28)
  %t31 = extractvalue {i32, i1} %t30, 0
  %t32 = extractvalue {i32, i1} %t30, 1
  br i1 %t32, label %L2910, label %L2911, !prof !0
L2910:
  br label %L2907  ; arithmetic overflow
L2911:
  %t35 = icmp sge i32 %t31, 0
  %t36 = icmp sle i32 %t31, 2147483647
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L2913, label %L2912, !prof !1
L2912:
  br label %L2907  ; bound check
L2913:
  store i32 %t31, ptr %t21  ; assignment
  br label %L2902
L2904:
  ; -- ELSE branch
  ; [turboada-runtime-legacy.ada:4883:83]
  ; ASSIGN .Busy :=
  %t39 = getelementptr i8, ptr %object_s7487, i64 0  ; field
  %t40 = load ptr, ptr %t39  ; .Counts
  %t41 = icmp eq ptr %t40, null
  br i1 %t41, label %L2914, label %L2915, !prof !0
L2914:
  br label %L2907  ; access check (null dereference)
L2915:
  %t42 = getelementptr i8, ptr %t40, i64 0  ; field
  %t44 = getelementptr i8, ptr %object_s7487, i64 0  ; field
  %t45 = load ptr, ptr %t44  ; .Counts
  %t46 = icmp eq ptr %t45, null
  br i1 %t46, label %L2916, label %L2917, !prof !0
L2916:
  br label %L2907  ; access check (null dereference)
L2917:
  %t47 = getelementptr i8, ptr %t45, i64 0  ; field
  %t48 = load i32, ptr %t47  ; .Busy
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L2918, label %L2919, !prof !0
L2918:
  br label %L2907  ; arithmetic overflow
L2919:
  %t56 = icmp sge i32 %t52, 0
  %t57 = icmp sle i32 %t52, 2147483647
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L2921, label %L2920, !prof !1
L2920:
  br label %L2907  ; bound check
L2921:
  store i32 %t52, ptr %t42  ; assignment
  br label %L2902
  ; -- END IF
L2902:
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4885:5]
; ============================================================
define linkonce_odr void @ada__containers__balanced_trees__finalize_s2860078277(ptr nonnull noalias nocapture dereferenceable(9) %p0) {
entry:
  %object_s7488 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:4887:9]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %object_s7488, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Counts
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp eq ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L2925, label %L2926  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2925:
  ; [turboada-runtime-legacy.ada:4887:38]
  ; RETURN from Finalize
  ret void
L2926:
  br label %L2924
  ; -- END IF
L2924:
  ; [turboada-runtime-legacy.ada:4888:9]
  ; IF statement
  ; -- evaluate condition
  %t13 = getelementptr i8, ptr %object_s7488, i64 8  ; field
  %t14 = load i8, ptr %t13  ; .Locking
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L2928, label %L2929  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2928:
  ; [turboada-runtime-legacy.ada:4888:32]
  ; ASSIGN .Lock :=
  %t17 = getelementptr i8, ptr %object_s7488, i64 0  ; field
  %t18 = load ptr, ptr %t17  ; .Counts
  %t19 = icmp eq ptr %t18, null
  br i1 %t19, label %L2930, label %L2931, !prof !0
L2930:
  br label %L2932
L2932:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; access check (null dereference)
  unreachable
L2931:
  %t21 = getelementptr i8, ptr %t18, i64 4  ; field
  %t23 = getelementptr i8, ptr %object_s7488, i64 0  ; field
  %t24 = load ptr, ptr %t23  ; .Counts
  %t25 = icmp eq ptr %t24, null
  br i1 %t25, label %L2933, label %L2934, !prof !0
L2933:
  br label %L2932  ; access check (null dereference)
L2934:
  %t26 = getelementptr i8, ptr %t24, i64 4  ; field
  %t27 = load i32, ptr %t26  ; .Lock
  %t28 = add i32 0, 1
  %t30 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t27, i32 %t28)
  %t31 = extractvalue {i32, i1} %t30, 0
  %t32 = extractvalue {i32, i1} %t30, 1
  br i1 %t32, label %L2935, label %L2936, !prof !0
L2935:
  br label %L2932  ; arithmetic overflow
L2936:
  %t35 = icmp sge i32 %t31, 0
  %t36 = icmp sle i32 %t31, 2147483647
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L2938, label %L2937, !prof !1
L2937:
  br label %L2932  ; bound check
L2938:
  store i32 %t31, ptr %t21  ; assignment
  br label %L2927
L2929:
  ; -- ELSE branch
  ; [turboada-runtime-legacy.ada:4888:83]
  ; ASSIGN .Busy :=
  %t39 = getelementptr i8, ptr %object_s7488, i64 0  ; field
  %t40 = load ptr, ptr %t39  ; .Counts
  %t41 = icmp eq ptr %t40, null
  br i1 %t41, label %L2939, label %L2940, !prof !0
L2939:
  br label %L2932  ; access check (null dereference)
L2940:
  %t42 = getelementptr i8, ptr %t40, i64 0  ; field
  %t44 = getelementptr i8, ptr %object_s7488, i64 0  ; field
  %t45 = load ptr, ptr %t44  ; .Counts
  %t46 = icmp eq ptr %t45, null
  br i1 %t46, label %L2941, label %L2942, !prof !0
L2941:
  br label %L2932  ; access check (null dereference)
L2942:
  %t47 = getelementptr i8, ptr %t45, i64 0  ; field
  %t48 = load i32, ptr %t47  ; .Busy
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L2943, label %L2944, !prof !0
L2943:
  br label %L2932  ; arithmetic overflow
L2944:
  %t56 = icmp sge i32 %t52, 0
  %t57 = icmp sle i32 %t52, 2147483647
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L2946, label %L2945, !prof !1
L2945:
  br label %L2932  ; bound check
L2946:
  store i32 %t52, ptr %t42  ; assignment
  br label %L2927
  ; -- END IF
L2927:
  ret void
}


; ============================================================
; PROCEDURE Check_Cursors
  ; [turboada-runtime-legacy.ada:4890:5]
; ============================================================
define linkonce_odr void @ada__containers__balanced_trees__check_cursors_s4070302389(ptr %p0) {
entry:
  %counts_s7489 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2948, label %L2947, !prof !1  ; stack extent probe
L2947:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2948
L2948:
  store ptr %p0, ptr %counts_s7489
  ; [turboada-runtime-legacy.ada:4890:62]
  ; IF statement
  ; -- evaluate condition
  ; apply Cursors_Prohibited (function)
  %t5 = load ptr, ptr %counts_s7489
  %t6 = call i8 @ada__containers__balanced_trees__cursors_prohibited_s3050149006(ptr %t5)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L2950, label %L2951  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2950:
  ; [turboada-runtime-legacy.ada:4890:98]
  ; RAISE program_error
  %t8 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t8)  ; raise statement
  unreachable
L2951:
  br label %L2949
  ; -- END IF
L2949:
  ret void
}


; ============================================================
; PROCEDURE Check_Elements
  ; [turboada-runtime-legacy.ada:4891:5]
; ============================================================
define linkonce_odr void @ada__containers__balanced_trees__check_elements_s4070302389(ptr %p0) {
entry:
  %counts_s7490 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2953, label %L2952, !prof !1  ; stack extent probe
L2952:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2953
L2953:
  store ptr %p0, ptr %counts_s7490
  ; [turboada-runtime-legacy.ada:4891:63]
  ; IF statement
  ; -- evaluate condition
  ; apply Elements_Prohibited (function)
  %t5 = load ptr, ptr %counts_s7490
  %t6 = call i8 @ada__containers__balanced_trees__elements_prohibited_s3050149006(ptr %t5)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L2955, label %L2956  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2955:
  ; [turboada-runtime-legacy.ada:4891:100]
  ; RAISE program_error
  %t8 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t8)  ; raise statement
  unreachable
L2956:
  br label %L2954
  ; -- END IF
L2954:
  ret void
}


; Protected body: Serials

; ============================================================
; PROCEDURE Next
  ; [turboada-runtime-legacy.ada:4893:7]
; ============================================================
define linkonce_odr void @ada__containers__balanced_trees__serials__next_s2701081346(ptr %__po, ptr nonnull noalias nocapture dereferenceable(4) %p0) {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %ada__containers__balanced_trees__serials__count_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %id_s7491 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime-legacy.ada:4893:50]
  ; ASSIGN Count :=
  %t6 = load i32, ptr %ada__containers__balanced_trees__serials__count_s0
  %t7 = add i32 0, 1
  %t9 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t6, i32 %t7)
  %t10 = extractvalue {i32, i1} %t9, 0
  %t11 = extractvalue {i32, i1} %t9, 1
  br i1 %t11, label %L2959, label %L2960, !prof !0
L2959:
  br label %L2961
L2961:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; arithmetic overflow
  unreachable
L2960:
  %t16 = icmp sge i32 %t10, 0
  %t17 = icmp sle i32 %t10, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L2963, label %L2962, !prof !1
L2962:
  br label %L2961  ; bound check
L2963:
  store i32 %t10, ptr %ada__containers__balanced_trees__serials__count_s0  ; assignment
  ; [turboada-runtime-legacy.ada:4893:70]
  ; ASSIGN Id :=
  %t19 = load i32, ptr %ada__containers__balanced_trees__serials__count_s0
  store i32 %t19, ptr %id_s7491  ; assignment
  ret void
}


; ============================================================
; FUNCTION Fresh_Serial
  ; [turboada-runtime-legacy.ada:4895:5]
; ============================================================
define linkonce_odr i32 @ada__containers__balanced_trees__fresh_serial_s2162345698() inlinehint personality ptr @__ada_personality {
entry:
  %id_s7492 = alloca i32
  %t6 = alloca i32  ; copy-in/copy-out temp
  %t13 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2965, label %L2964, !prof !1  ; stack extent probe
L2964:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2965
L2965:
  ; [turboada-runtime-legacy.ada:4895:46]
  ; RETURN from Fresh_Serial
  ; [turboada-runtime-legacy.ada:4895:46]
  ; DECLARE expression
  ; [turboada-runtime-legacy.ada:4895:54]
  ; VAR Id : i32
  ; [turboada-runtime-legacy.ada:4895:74]
  ; CALL Next
  ; apply Next (procedure)
  %t7 = load i1, ptr @ada__containers__balanced_trees__serials__next_s2701081346.elab  ; access-before-elaboration flag of Next
  br i1 %t7, label %L2967, label %L2966, !prof !1
L2966:
  br label %L2968
L2968:
  %t8 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t8)  ; subprogram body not yet elaborated
  unreachable
L2967:
  %t10 = add i32 0, 0  ; static level
  %t11 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t10, ptr %t11 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @ada__containers__balanced_trees__serials)
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L2970
L2972:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L2971
L2970:
  invoke void @ada__containers__balanced_trees__serials__next_s2701081346(ptr @ada__containers__balanced_trees__serials, ptr %t6)
          to label %L2974 unwind label %L2973
L2974:
  %t15 = load i32, ptr %t6  ; copy-out
  %t18 = icmp sge i32 %t15, 0
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L2976, label %L2975, !prof !1
L2975:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  %t22 = inttoptr i64 %t21 to ptr
  store ptr %t22, ptr @__current_exception  ; bound check
  %t23 = load ptr, ptr @__pending_detail
  store ptr %t23, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2972
L2976:
  store i32 %t15, ptr %id_s7492  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr @ada__containers__balanced_trees__serials)
  br label %L2969
L2973:
  %t24 = landingpad { ptr, i32 }
          cleanup
  br label %L2972
L2971:
  call void @__ada_prot_unlock(ptr @ada__containers__balanced_trees__serials)
  call void @__ada_reraise()
  unreachable
L2969:
  ; -- the value of the DECLARE expression
  %t25 = load i32, ptr %id_s7492
  ret i32 %t25
}


; Protected body: Object_Lock

; Entry barrier of Seize: RM 9.5.3 evaluates it under the lock,
; and an exception in it gives every queued caller PROGRAM_ERROR
define internal i1 @ada__containers__balanced_trees__object_lock__seize_s1209.bar(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__err) nounwind uwtable {
entry:
  %t7 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %ada__containers__balanced_trees__object_lock__serial_s1208 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %ada__containers__balanced_trees__object_lock__held_s0 = getelementptr i8, ptr %__po, i64 52  ; protected component
  %ada__containers__balanced_trees__object_lock__open_s0 = getelementptr i8, ptr %__po, i64 53  ; protected component
  %ada__containers__balanced_trees__object_lock__sharers_s0 = getelementptr i8, ptr %__po, i64 54  ; protected component
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2979
L2981:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2980
L2979:
  %t9 = load i8, ptr %ada__containers__balanced_trees__object_lock__held_s0
  %t11 = icmp ne i8 %t9, 0
  %t12 = xor i1 %t11, 1
  %t10 = zext i1 %t12 to i8
  %t13 = icmp ne i8 %t10, 0
  br label %Landthen_check2985
Landthen_check2985:
  br i1 %t13, label %Landthen_right2983, label %Landthen_done2984
Landthen_right2983:
  %t14 = load i32, ptr %ada__containers__balanced_trees__object_lock__sharers_s0
  %t15 = add i32 0, 0
  %t16 = icmp eq i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Landthen_merge2986
Landthen_merge2986:
  br label %Landthen_done2984
Landthen_done2984:
  %t19 = phi i1 [ false, %Landthen_check2985 ], [ %t18, %Landthen_merge2986 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  ret i1 %t21
L2980:
  %t22 = call i64 @__ada_current_exception()
  store i64 %t22, ptr %__err
  ret i1 0  ; the service loop turns this into PROGRAM_ERROR
}


; Entry body of Seize: the servicing thread runs it under the lock,
; exactly as a caller runs a monitor accept body
define internal ptr @ada__containers__balanced_trees__object_lock__seize_s1209.ent(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__rv) nounwind uwtable {
entry:
  %t7 = alloca ptr  ; requeued call, if any
  %t9 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %ada__containers__balanced_trees__object_lock__serial_s1208 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %ada__containers__balanced_trees__object_lock__held_s0 = getelementptr i8, ptr %__po, i64 52  ; protected component
  %ada__containers__balanced_trees__object_lock__open_s0 = getelementptr i8, ptr %__po, i64 53  ; protected component
  %ada__containers__balanced_trees__object_lock__sharers_s0 = getelementptr i8, ptr %__po, i64 54  ; protected component
  %t6 = getelementptr i8, ptr %__rv, i64 0
  store ptr null, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L2990
L2992:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L2991
L2990:
  ; [turboada-runtime-legacy.ada:4897:7]
  ; BLOCK (anonymous)
  ; [turboada-runtime-legacy.ada:4897:63]
  ; ASSIGN Held :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %ada__containers__balanced_trees__object_lock__held_s0  ; assignment
  br label %L2989
L2991:
  %t13 = call i64 @__ada_current_exception()
  %t13_ep = getelementptr i8, ptr %t6, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %t13, ptr %t13_ep  ; bridge exception to caller
  %t14 = call ptr @__ada_message_export()
  %t14_mp = getelementptr i8, ptr %t6, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr %t14, ptr %t14_mp  ; and its message
  ret ptr null  ; the caller raises it from the record
L2989:
  %t15 = load ptr, ptr %t7  ; requeued?
  ret ptr %t15
}


; Entry barrier of Share: RM 9.5.3 evaluates it under the lock,
; and an exception in it gives every queued caller PROGRAM_ERROR
define internal i1 @ada__containers__balanced_trees__object_lock__share_s1210.bar(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__err) nounwind uwtable {
entry:
  %t7 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %ada__containers__balanced_trees__object_lock__serial_s1208 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %ada__containers__balanced_trees__object_lock__held_s0 = getelementptr i8, ptr %__po, i64 52  ; protected component
  %ada__containers__balanced_trees__object_lock__open_s0 = getelementptr i8, ptr %__po, i64 53  ; protected component
  %ada__containers__balanced_trees__object_lock__sharers_s0 = getelementptr i8, ptr %__po, i64 54  ; protected component
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L2996
L2998:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L2997
L2996:
  %t9 = load i8, ptr %ada__containers__balanced_trees__object_lock__open_s0
  %t10 = icmp ne i8 %t9, 0
  br label %Lorelse_check3002
Lorelse_check3002:
  br i1 %t10, label %Lorelse_done3001, label %Lorelse_right3000
Lorelse_right3000:
  %t11 = load i8, ptr %ada__containers__balanced_trees__object_lock__held_s0
  %t13 = icmp ne i8 %t11, 0
  %t14 = xor i1 %t13, 1
  %t12 = zext i1 %t14 to i8
  %t15 = icmp ne i8 %t12, 0
  br label %Landthen_check3005
Landthen_check3005:
  br i1 %t15, label %Landthen_right3003, label %Landthen_done3004
Landthen_right3003:
  %t17 = add i32 0, 0  ; entry index (simple entry)
  %t18 = sext i32 %t17 to i64
  %t19 = call i32 @__ada_prot_count(ptr %__po, i64 %t18)
  %t20 = add i32 0, 0
  %t21 = icmp eq i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br label %Landthen_merge3006
Landthen_merge3006:
  br label %Landthen_done3004
Landthen_done3004:
  %t24 = phi i1 [ false, %Landthen_check3005 ], [ %t23, %Landthen_merge3006 ]
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Lorelse_merge3007
Lorelse_merge3007:
  br label %Lorelse_done3001
Lorelse_done3001:
  %t27 = phi i1 [ true, %Lorelse_check3002 ], [ %t26, %Lorelse_merge3007 ]
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  ret i1 %t29
L2997:
  %t30 = call i64 @__ada_current_exception()
  store i64 %t30, ptr %__err
  ret i1 0  ; the service loop turns this into PROGRAM_ERROR
}


; Entry body of Share: the servicing thread runs it under the lock,
; exactly as a caller runs a monitor accept body
define internal ptr @ada__containers__balanced_trees__object_lock__share_s1210.ent(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__rv) nounwind uwtable {
entry:
  %t7 = alloca ptr  ; requeued call, if any
  %t9 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %ada__containers__balanced_trees__object_lock__serial_s1208 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %ada__containers__balanced_trees__object_lock__held_s0 = getelementptr i8, ptr %__po, i64 52  ; protected component
  %ada__containers__balanced_trees__object_lock__open_s0 = getelementptr i8, ptr %__po, i64 53  ; protected component
  %ada__containers__balanced_trees__object_lock__sharers_s0 = getelementptr i8, ptr %__po, i64 54  ; protected component
  %t6 = getelementptr i8, ptr %__rv, i64 0
  store ptr null, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L3011
L3013:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L3012
L3011:
  ; [turboada-runtime-legacy.ada:4898:7]
  ; BLOCK (anonymous)
  ; [turboada-runtime-legacy.ada:4898:82]
  ; ASSIGN Sharers :=
  %t11 = load i32, ptr %ada__containers__balanced_trees__object_lock__sharers_s0
  %t12 = add i32 0, 1
  %t14 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t11, i32 %t12)
  %t15 = extractvalue {i32, i1} %t14, 0
  %t16 = extractvalue {i32, i1} %t14, 1
  br i1 %t16, label %L3015, label %L3016, !prof !0
L3015:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  %t18 = inttoptr i64 %t17 to ptr
  store ptr %t18, ptr @__current_exception  ; arithmetic overflow
  %t19 = load ptr, ptr @__pending_detail
  store ptr %t19, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L3013
L3016:
  %t23 = icmp sge i32 %t15, 0
  %t24 = icmp sle i32 %t15, 2147483647
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L3018, label %L3017, !prof !1
L3017:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L3013
L3018:
  store i32 %t15, ptr %ada__containers__balanced_trees__object_lock__sharers_s0  ; assignment
  br label %L3010
L3012:
  %t29 = call i64 @__ada_current_exception()
  %t29_ep = getelementptr i8, ptr %t6, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %t29, ptr %t29_ep  ; bridge exception to caller
  %t30 = call ptr @__ada_message_export()
  %t30_mp = getelementptr i8, ptr %t6, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr %t30, ptr %t30_mp  ; and its message
  ret ptr null  ; the caller raises it from the record
L3010:
  %t31 = load ptr, ptr %t7  ; requeued?
  ret ptr %t31
}


; ============================================================
; PROCEDURE Admit
  ; [turboada-runtime-legacy.ada:4899:7]
; ============================================================
define linkonce_odr void @ada__containers__balanced_trees__object_lock__admit_s3825267641(ptr %__po) nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %ada__containers__balanced_trees__object_lock__serial_s1208 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %ada__containers__balanced_trees__object_lock__held_s0 = getelementptr i8, ptr %__po, i64 52  ; protected component
  %ada__containers__balanced_trees__object_lock__open_s0 = getelementptr i8, ptr %__po, i64 53  ; protected component
  %ada__containers__balanced_trees__object_lock__sharers_s0 = getelementptr i8, ptr %__po, i64 54  ; protected component
  ; [turboada-runtime-legacy.ada:4899:32]
  ; ASSIGN Open :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %ada__containers__balanced_trees__object_lock__open_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Release
  ; [turboada-runtime-legacy.ada:4900:7]
; ============================================================
define linkonce_odr void @ada__containers__balanced_trees__object_lock__release_s4196202084(ptr %__po, i8 %p0) {
entry:
  %shared_s7493 = alloca i8
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %ada__containers__balanced_trees__object_lock__serial_s1208 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %ada__containers__balanced_trees__object_lock__held_s0 = getelementptr i8, ptr %__po, i64 52  ; protected component
  %ada__containers__balanced_trees__object_lock__open_s0 = getelementptr i8, ptr %__po, i64 53  ; protected component
  %ada__containers__balanced_trees__object_lock__sharers_s0 = getelementptr i8, ptr %__po, i64 54  ; protected component
  store i8 %p0, ptr %shared_s7493
  ; [turboada-runtime-legacy.ada:4902:11]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i8, ptr %shared_s7493
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L3024, label %L3025  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3024:
  ; [turboada-runtime-legacy.ada:4902:26]
  ; ASSIGN Sharers :=
  %t8 = load i32, ptr %ada__containers__balanced_trees__object_lock__sharers_s0
  %t9 = add i32 0, 1
  %t11 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t8, i32 %t9)
  %t12 = extractvalue {i32, i1} %t11, 0
  %t13 = extractvalue {i32, i1} %t11, 1
  br i1 %t13, label %L3026, label %L3027, !prof !0
L3026:
  br label %L3028
L3028:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; arithmetic overflow
  unreachable
L3027:
  %t18 = icmp sge i32 %t12, 0
  %t19 = icmp sle i32 %t12, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L3030, label %L3029, !prof !1
L3029:
  br label %L3028  ; bound check
L3030:
  store i32 %t12, ptr %ada__containers__balanced_trees__object_lock__sharers_s0  ; assignment
  br label %L3023
L3025:
  ; -- ELSE branch
  ; [turboada-runtime-legacy.ada:4902:55]
  ; ASSIGN Held :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %ada__containers__balanced_trees__object_lock__held_s0  ; assignment
  ; [turboada-runtime-legacy.ada:4902:70]
  ; ASSIGN Open :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %ada__containers__balanced_trees__object_lock__open_s0  ; assignment
  br label %L3023
  ; -- END IF
L3023:
  ret void
}


; ============================================================
; PROCEDURE Take
  ; [turboada-runtime-legacy.ada:4905:5]
; ============================================================
define linkonce_odr void @ada__containers__balanced_trees__take_s3467021900(ptr %p0, i8 %p1) {
entry:
  %lock_s7495 = alloca ptr
  %mode_s7496 = alloca i8
  %t59 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L3032, label %L3031, !prof !1  ; stack extent probe
L3031:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L3032
L3032:
  store ptr %p0, ptr %lock_s7495
  store i8 %p1, ptr %mode_s7496
  ; [turboada-runtime-legacy.ada:4907:9]
  ; IF statement
  ; -- evaluate condition
  %t5 = load ptr, ptr %lock_s7495
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp eq ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L3034, label %L3035  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3034:
  ; [turboada-runtime-legacy.ada:4907:29]
  ; RETURN from Take
  ret void
L3035:
  br label %L3033
  ; -- END IF
L3033:
  ; [turboada-runtime-legacy.ada:4908:9]
  ; IF statement
  ; -- evaluate condition
  %t10 = load i8, ptr %mode_s7496, !range !7
  %t12 = icmp eq i8 %t10, 1
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L3037, label %L3038  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3037:
  ; [turboada-runtime-legacy.ada:4908:32]
  ; CALL Share
  ; apply Share (symbol)
  ; Entry call: Share
  %t15 = load ptr, ptr %lock_s7495
  %t16 = icmp eq ptr %t15, null
  br i1 %t16, label %L3039, label %L3040, !prof !0
L3039:
  br label %L3041
L3041:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; access check (null dereference)
  unreachable
L3040:
  %t18 = call ptr @llvm.stacksave.p0()
  %t19 = inttoptr i64 0 to ptr  ; no parameters
  %t20 = add i32 0, 0  ; static level
  %t21 = getelementptr i8, ptr %t15, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t20, ptr %t21 monotonic, align 4  ; the level its bodies read
  %t22 = add i32 0, 1000  ; entry index (simple entry)
  %t23 = sext i32 %t22 to i64
  %t24 = add i64 0, 9223372036854775807  ; no deadline
  %t25 = call i8 @__ada_prot_entry_call(ptr %t15, i64 %t23, ptr %t19, i64 %t24)
  %t26 = load ptr, ptr @__self_task
  %t27 = icmp ne ptr %t26, null
  br i1 %t27, label %L3043, label %L3042
L3043:
  %t28 = getelementptr i8, ptr %t26, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t29 = load atomic i8, ptr %t28 monotonic, align 1
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L3044, label %L3042, !prof !0
L3044:
  br label %L3045
L3045:
  %t31 = ptrtoint ptr @__exc.abort to i64
  call void @__ada_raise(i64 %t31)  ; an aborted task completes here, unwinding to its body
  unreachable
L3042:
  call void @llvm.stackrestore.p0(ptr %t18)
  br label %L3036
L3038:
  ; -- ELSE branch
  ; [turboada-runtime-legacy.ada:4908:49]
  ; CALL Seize
  ; apply Seize (symbol)
  ; Entry call: Seize
  %t32 = load ptr, ptr %lock_s7495
  %t33 = icmp eq ptr %t32, null
  br i1 %t33, label %L3046, label %L3047, !prof !0
L3046:
  br label %L3041  ; access check (null dereference)
L3047:
  %t34 = call ptr @llvm.stacksave.p0()
  %t35 = inttoptr i64 0 to ptr  ; no parameters
  %t36 = add i32 0, 0  ; static level
  %t37 = getelementptr i8, ptr %t32, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t36, ptr %t37 monotonic, align 4  ; the level its bodies read
  %t38 = add i32 0, 0  ; entry index (simple entry)
  %t39 = sext i32 %t38 to i64
  %t40 = add i64 0, 9223372036854775807  ; no deadline
  %t41 = call i8 @__ada_prot_entry_call(ptr %t32, i64 %t39, ptr %t35, i64 %t40)
  %t42 = load ptr, ptr @__self_task
  %t43 = icmp ne ptr %t42, null
  br i1 %t43, label %L3049, label %L3048
L3049:
  %t44 = getelementptr i8, ptr %t42, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t45 = load atomic i8, ptr %t44 monotonic, align 1
  %t46 = icmp ne i8 %t45, 0
  br i1 %t46, label %L3050, label %L3048, !prof !0
L3050:
  br label %L3045  ; an aborted task completes here, unwinding to its body
L3048:
  call void @llvm.stackrestore.p0(ptr %t34)
  br label %L3036
  ; -- END IF
L3036:
  ; [turboada-runtime-legacy.ada:4909:9]
  ; IF statement
  ; -- evaluate condition
  %t47 = load i8, ptr %mode_s7496, !range !7
  %t49 = icmp eq i8 %t47, 2
  %t50 = zext i1 %t49 to i8
  %t51 = icmp ne i8 %t50, 0
  br i1 %t51, label %L3052, label %L3053  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3052:
  ; [turboada-runtime-legacy.ada:4909:32]
  ; CALL Admit
  ; apply Admit (procedure)
  %t52 = load i1, ptr @ada__containers__balanced_trees__object_lock__admit_s3825267641.elab  ; access-before-elaboration flag of Admit
  br i1 %t52, label %L3055, label %L3054, !prof !1
L3054:
  br label %L3056
L3056:
  %t53 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t53)  ; subprogram body not yet elaborated
  unreachable
L3055:
  %t54 = load ptr, ptr %lock_s7495
  %t55 = icmp eq ptr %t54, null
  br i1 %t55, label %L3057, label %L3058, !prof !0
L3057:
  br label %L3041  ; access check (null dereference)
L3058:
  %t56 = add i32 0, 0  ; static level
  %t57 = getelementptr i8, ptr %t54, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t56, ptr %t57 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %t54)
  %t58 = call ptr @__ada_master_current()
  store ptr %t58, ptr %t59
  br label %L3060
L3062:
  %t60 = load ptr, ptr %t59
  call void @__ada_master_unwind(ptr %t60)
  br label %L3061
L3060:
  call void @ada__containers__balanced_trees__object_lock__admit_s3825267641(ptr %t54)
  call void @__ada_prot_service(ptr %t54)
  br label %L3059
L3061:
  call void @__ada_prot_service(ptr %t54)
  call void @__ada_reraise()
  unreachable
L3059:
  br label %L3051
L3053:
  br label %L3051
  ; -- END IF
L3051:
  ret void
}


; ============================================================
; PROCEDURE Drop
  ; [turboada-runtime-legacy.ada:4911:5]
; ============================================================
define linkonce_odr void @ada__containers__balanced_trees__drop_s3467021900(ptr %p0, i8 %p1) personality ptr @__ada_personality {
entry:
  %lock_s7498 = alloca ptr
  %mode_s7499 = alloca i8
  %t22 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L3065, label %L3064, !prof !1  ; stack extent probe
L3064:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L3065
L3065:
  store ptr %p0, ptr %lock_s7498
  store i8 %p1, ptr %mode_s7499
  ; [turboada-runtime-legacy.ada:4911:68]
  ; IF statement
  ; -- evaluate condition
  %t5 = load ptr, ptr %lock_s7498
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp ne ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L3067, label %L3068  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3067:
  ; [turboada-runtime-legacy.ada:4911:89]
  ; CALL Release
  ; apply Release (procedure)
  %t10 = load i8, ptr %mode_s7499, !range !7
  %t12 = icmp eq i8 %t10, 1
  %t13 = zext i1 %t12 to i8
  %t14 = load i1, ptr @ada__containers__balanced_trees__object_lock__release_s4196202084.elab  ; access-before-elaboration flag of Release
  br i1 %t14, label %L3070, label %L3069, !prof !1
L3069:
  br label %L3071
L3071:
  %t15 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t15)  ; subprogram body not yet elaborated
  unreachable
L3070:
  %t16 = load ptr, ptr %lock_s7498
  %t17 = icmp eq ptr %t16, null
  br i1 %t17, label %L3072, label %L3073, !prof !0
L3072:
  br label %L3074
L3074:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; access check (null dereference)
  unreachable
L3073:
  %t19 = add i32 0, 0  ; static level
  %t20 = getelementptr i8, ptr %t16, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t19, ptr %t20 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %t16)
  %t21 = call ptr @__ada_master_current()
  store ptr %t21, ptr %t22
  br label %L3076
L3078:
  %t23 = load ptr, ptr %t22
  call void @__ada_master_unwind(ptr %t23)
  br label %L3077
L3076:
  invoke void @ada__containers__balanced_trees__object_lock__release_s4196202084(ptr %t16, i8 %t13)
          to label %L3080 unwind label %L3079
L3080:
  call void @__ada_prot_service(ptr %t16)
  br label %L3075
L3079:
  %t24 = landingpad { ptr, i32 }
          cleanup
  br label %L3078
L3077:
  call void @__ada_prot_service(ptr %t16)
  call void @__ada_reraise()
  unreachable
L3075:
  br label %L3066
L3068:
  br label %L3066
  ; -- END IF
L3066:
  ret void
}


; Package body elaboration
define linkonce_odr void @ada__containers__balanced_trees___elab() nounwind uwtable {
entry:
  store i1 true, ptr @ada__containers__balanced_trees__initialize_s2860078277.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__finalize_s2860078277.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__check_cursors_s4070302389.elab  ; Check_Cursors body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__check_elements_s4070302389.elab  ; Check_Elements body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__serials__next_s2701081346.elab  ; Next body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__fresh_serial_s2162345698.elab  ; Fresh_Serial body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__object_lock__admit_s3825267641.elab  ; Admit body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__object_lock__release_s4196202084.elab  ; Release body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__guards.elab  ; Guards body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__indefinite.elab  ; Indefinite body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__trees.elab  ; Trees body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__tables.elab  ; Tables body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__maps.elab  ; Maps body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__sets.elab  ; Sets body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__hashed_maps.elab  ; Hashed_Maps body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__hashed_sets.elab  ; Hashed_Sets body elaborated
  store i1 true, ptr @ada__containers__balanced_trees.elab  ; Balanced_Trees body elaborated
  ret void
}


; Package body elaboration
define linkonce_odr void @ada__containers___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L3084, label %L3083, !prof !1  ; stack extent probe
L3083:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L3084
L3084:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L3086, label %L3085, !prof !1
L3085:
  br label %L3087
L3087:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L3086:
  %t13 = getelementptr i8, ptr %t5, i64 48  ; Count default
  store i32 %t6, ptr %t13
  store i1 true, ptr @ada__containers__exclusive_lock__release_s3825267641.elab  ; Release body elaborated
  store i1 true, ptr @ada__containers__initialize_s2835775280.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s2835775280.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__initialize_s4129986124.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s4129986124.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__initialize_s3476503371.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s3476503371.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__generic_sort.elab  ; Generic_Sort body elaborated
  store i1 true, ptr @ada__containers__generic_array_sort.elab  ; Generic_Array_Sort body elaborated
  store i1 true, ptr @ada__containers__generic_constrained_array_sort.elab  ; Generic_Constrained_Array_Sort body elaborated
  store i1 true, ptr @ada__containers__direct_storage.elab  ; Direct_Storage body elaborated
  store i1 true, ptr @ada__containers__indirect_storage.elab  ; Indirect_Storage body elaborated
  call void @ada__containers__balanced_trees___elab()  ; nested package body
  store i1 true, ptr @ada__containers__bounded_hashed_maps.elab  ; Bounded_Hashed_Maps body elaborated
  store i1 true, ptr @ada__containers__bounded_hashed_sets.elab  ; Bounded_Hashed_Sets body elaborated
  store i1 true, ptr @ada__containers__vector_core.elab  ; Vector_Core body elaborated
  store i1 true, ptr @ada__containers__list_core.elab  ; List_Core body elaborated
  store i1 true, ptr @ada__containers__holder_core.elab  ; Holder_Core body elaborated
  store i1 true, ptr @ada__containers.elab  ; Containers body elaborated
  ret void
}


; String constants
@ada__containers.elab = linkonce_odr global i1 false
@ada__containers__exclusive_lock__release_s3825267641.elab = linkonce_odr global i1 false
@ada__containers__generic_array_sort.elab = linkonce_odr global i1 false
@ada__containers__generic_constrained_array_sort.elab = linkonce_odr global i1 false
@ada__containers__generic_sort.elab = linkonce_odr global i1 false
@ada__containers__direct_storage.elab = linkonce_odr global i1 false
@ada__containers__indirect_storage.elab = linkonce_odr global i1 false
@ada__containers__vector_core.elab = linkonce_odr global i1 false
@ada__containers__list_core.elab = linkonce_odr global i1 false
@ada__containers__holder_core.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__initialize_s2860078277.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__finalize_s2860078277.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__check_cursors_s4070302389.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__check_elements_s4070302389.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__serials__next_s2701081346.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__fresh_serial_s2162345698.elab = linkonce_odr global i1 false
@__prot.ada__containers__balanced_trees__object_lock.entries = internal constant [2 x { ptr, ptr }] [{ ptr, ptr } { ptr @ada__containers__balanced_trees__object_lock__seize_s1209.bar, ptr @ada__containers__balanced_trees__object_lock__seize_s1209.ent }, { ptr, ptr } { ptr @ada__containers__balanced_trees__object_lock__share_s1210.bar, ptr @ada__containers__balanced_trees__object_lock__share_s1210.ent }]
@ada__containers__balanced_trees__object_lock__admit_s3825267641.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__object_lock__release_s4196202084.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__guards.elab = linkonce_odr global i1 false
@__rt_cbnd_47 = internal global i64 zeroinitializer
@ada__containers__balanced_trees__indefinite.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__trees.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__tables.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__maps.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__sets.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__hashed_maps.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__hashed_sets.elab = linkonce_odr global i1 false
@ada__containers__bounded_hashed_maps.elab = linkonce_odr global i1 false
@ada__containers__bounded_hashed_sets.elab = linkonce_odr global i1 false
@ada__containers__initialize_s2835775280.elab = linkonce_odr global i1 false
@ada__containers__finalize_s2835775280.elab = linkonce_odr global i1 false
@ada__containers__initialize_s4129986124.elab = linkonce_odr global i1 false
@ada__containers__finalize_s4129986124.elab = linkonce_odr global i1 false
@ada__containers__initialize_s3476503371.elab = linkonce_odr global i1 false
@ada__containers__finalize_s3476503371.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees.elab = linkonce_odr global i1 false
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:43:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:45:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:47:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:50:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:52:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:54:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:56:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:58:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:61:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:63:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:65:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:67:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:69:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:72:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:74:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:76:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:78:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:80:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:83:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:85:3]
; Implicit equality for type Cursor
define internal i1 @_ada_eq_Cursor_462(ptr %0, ptr %1) {
entry:
  %t2 = getelementptr i8, ptr %0, i64 0
  %t3 = getelementptr i8, ptr %1, i64 0
  %t4 = call i32 @memcmp (ptr %t2, ptr %t3, i64 16)
  %t5 = icmp eq i32 %t4, 0
  ret i1 %t5
}

define linkonce_odr void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.initialize(ptr %0) personality ptr @__ada_personality {
entry:
  %t2 = alloca i32  ; finalization cursor
  %t4 = alloca ptr
  %t6 = alloca ptr  ; anonymous object
  store ptr null, ptr %t6
  %t11 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  store i32 0, ptr %t2
  %t3 = call ptr @__ada_master_current()
  store ptr %t3, ptr %t4
  br label %L3248
L3250:
  %t5 = load ptr, ptr %t4
  call void @__ada_master_unwind(ptr %t5)
  br label %L3249
L3248:
  store ptr %t1, ptr %t6
  store i32 1, ptr %t2
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__initialize_s3302379233(ptr %t1)
          to label %L3252 unwind label %L3251
L3252:
  br label %L3253
L3251:
  %t7 = landingpad { ptr, i32 }
          cleanup
  br label %L3250
L3249:
  %t8 = call i64 @__ada_current_exception()
  %t9 = load ptr, ptr @__reported_detail
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L3254
L3256:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L3255
L3254:
  br label %L3258
L3258:
  %t13 = load i32, ptr %t2
  switch i32 %t13, label %L3259 [ i32 1, label %L3260 ]
L3260:
  store i32 0, ptr %t2
  %t14 = load ptr, ptr %t6
  %t15 = icmp ne ptr %t14, null
  br i1 %t15, label %L3261, label %L3258
L3261:
  store ptr null, ptr %t6
  br label %L3258
L3255:
  store i8 1, ptr @__finalize_failed
  br label %L3258
L3259:
  %t16 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L3262, label %L3263, !prof !0
L3262:
  br label %L3264
L3264:
  %t18 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t18)  ; a Finalize propagated an exception
  unreachable
L3263:
  store ptr %t9, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t8)  ; propagates after finalization
  unreachable
L3253:
  ret void
}

define linkonce_odr void @sparrow__http__limits__bucket_maps__core__table__guard__lock_hold.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L3265
L3267:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L3266
L3265:
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__finalize_s3302379233(ptr %t1)
          to label %L3269 unwind label %L3268
L3269:
  br label %L3270
L3268:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L3267
L3266:
  store i8 1, ptr @__finalize_failed
  br label %L3270
L3270:
  ret void
}

define linkonce_odr void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.initialize(ptr %0) personality ptr @__ada_personality {
entry:
  %t2 = alloca i32  ; finalization cursor
  %t4 = alloca ptr
  %t6 = alloca ptr  ; anonymous object
  store ptr null, ptr %t6
  %t11 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  store i32 0, ptr %t2
  %t3 = call ptr @__ada_master_current()
  store ptr %t3, ptr %t4
  br label %L3271
L3273:
  %t5 = load ptr, ptr %t4
  call void @__ada_master_unwind(ptr %t5)
  br label %L3272
L3271:
  store ptr %t1, ptr %t6
  store i32 1, ptr %t2
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__initialize_s4250554248(ptr %t1)
          to label %L3275 unwind label %L3274
L3275:
  br label %L3276
L3274:
  %t7 = landingpad { ptr, i32 }
          cleanup
  br label %L3273
L3272:
  %t8 = call i64 @__ada_current_exception()
  %t9 = load ptr, ptr @__reported_detail
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L3277
L3279:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L3278
L3277:
  br label %L3281
L3281:
  %t13 = load i32, ptr %t2
  switch i32 %t13, label %L3282 [ i32 1, label %L3283 ]
L3283:
  store i32 0, ptr %t2
  %t14 = load ptr, ptr %t6
  %t15 = icmp ne ptr %t14, null
  br i1 %t15, label %L3284, label %L3281
L3284:
  store ptr null, ptr %t6
  br label %L3281
L3278:
  store i8 1, ptr @__finalize_failed
  br label %L3281
L3282:
  %t16 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L3285, label %L3286, !prof !0
L3285:
  br label %L3287
L3287:
  %t18 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t18)  ; a Finalize propagated an exception
  unreachable
L3286:
  store ptr %t9, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t8)  ; propagates after finalization
  unreachable
L3276:
  ret void
}

define linkonce_odr void @sparrow__http__limits__bucket_maps__core__table__guard__pair_hold.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L3288
L3290:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L3289
L3288:
  invoke void @sparrow__http__limits__bucket_maps__core__table__guard__finalize_s4250554248(ptr %t1)
          to label %L3292 unwind label %L3291
L3292:
  br label %L3293
L3291:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L3290
L3289:
  store i8 1, ptr @__finalize_failed
  br label %L3293
L3293:
  ret void
}

define linkonce_odr void @sparrow__http__limits__bucket_maps__core__map.initialize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 4  ; Guard
  call void @sparrow__http__limits__bucket_maps__core__table__handle.initialize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__http__limits__bucket_maps__core__map.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 4  ; Guard
  call void @sparrow__http__limits__bucket_maps__core__table__handle.finalize(ptr %t2)
  ret void
}

define linkonce_odr void @ada__containers__balanced_trees__hold.initialize(ptr %0) personality ptr @__ada_personality {
entry:
  %t2 = alloca i32  ; finalization cursor
  %t4 = alloca ptr
  %t6 = alloca ptr  ; anonymous object
  store ptr null, ptr %t6
  %t11 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  store i32 0, ptr %t2
  %t3 = call ptr @__ada_master_current()
  store ptr %t3, ptr %t4
  br label %L3294
L3296:
  %t5 = load ptr, ptr %t4
  call void @__ada_master_unwind(ptr %t5)
  br label %L3295
L3294:
  store ptr %t1, ptr %t6
  store i32 1, ptr %t2
  invoke void @ada__containers__balanced_trees__initialize_s2860078277(ptr %t1)
          to label %L3298 unwind label %L3297
L3298:
  br label %L3299
L3297:
  %t7 = landingpad { ptr, i32 }
          cleanup
  br label %L3296
L3295:
  %t8 = call i64 @__ada_current_exception()
  %t9 = load ptr, ptr @__reported_detail
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L3300
L3302:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L3301
L3300:
  br label %L3304
L3304:
  %t13 = load i32, ptr %t2
  switch i32 %t13, label %L3305 [ i32 1, label %L3306 ]
L3306:
  store i32 0, ptr %t2
  %t14 = load ptr, ptr %t6
  %t15 = icmp ne ptr %t14, null
  br i1 %t15, label %L3307, label %L3304
L3307:
  store ptr null, ptr %t6
  br label %L3304
L3301:
  store i8 1, ptr @__finalize_failed
  br label %L3304
L3305:
  %t16 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L3308, label %L3309, !prof !0
L3308:
  br label %L3310
L3310:
  %t18 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t18)  ; a Finalize propagated an exception
  unreachable
L3309:
  store ptr %t9, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t8)  ; propagates after finalization
  unreachable
L3299:
  ret void
}

define linkonce_odr void @ada__containers__balanced_trees__hold.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L3311
L3313:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L3312
L3311:
  invoke void @ada__containers__balanced_trees__finalize_s2860078277(ptr %t1)
          to label %L3315 unwind label %L3314
L3315:
  br label %L3316
L3314:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L3313
L3312:
  store i8 1, ptr @__finalize_failed
  br label %L3316
L3316:
  ret void
}

define linkonce_odr void @sparrow__http__limits__bucket_shards.initialize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 8  ; Shards
  call void @sparrow__http__limits__shard_array.initialize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__http__limits__bucket_shards.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 8  ; Shards
  call void @sparrow__http__limits__shard_array.finalize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__http__limits__bucket_maps__core__table__handle.initialize(ptr %0) personality ptr @__ada_personality {
entry:
  %t2 = alloca i32  ; finalization cursor
  %t4 = alloca ptr
  %t6 = alloca ptr  ; anonymous object
  store ptr null, ptr %t6
  %t11 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  store i32 0, ptr %t2
  %t3 = call ptr @__ada_master_current()
  store ptr %t3, ptr %t4
  br label %L3340
L3342:
  %t5 = load ptr, ptr %t4
  call void @__ada_master_unwind(ptr %t5)
  br label %L3341
L3340:
  store ptr %t1, ptr %t6
  store i32 1, ptr %t2
  invoke void @sparrow__http__limits__bucket_maps__core__table__initialize_s3247733943(ptr %t1)
          to label %L3344 unwind label %L3343
L3344:
  br label %L3345
L3343:
  %t7 = landingpad { ptr, i32 }
          cleanup
  br label %L3342
L3341:
  %t8 = call i64 @__ada_current_exception()
  %t9 = load ptr, ptr @__reported_detail
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L3346
L3348:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L3347
L3346:
  br label %L3350
L3350:
  %t13 = load i32, ptr %t2
  switch i32 %t13, label %L3351 [ i32 1, label %L3352 ]
L3352:
  store i32 0, ptr %t2
  %t14 = load ptr, ptr %t6
  %t15 = icmp ne ptr %t14, null
  br i1 %t15, label %L3353, label %L3350
L3353:
  store ptr null, ptr %t6
  br label %L3350
L3347:
  store i8 1, ptr @__finalize_failed
  br label %L3350
L3351:
  %t16 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L3354, label %L3355, !prof !0
L3354:
  br label %L3356
L3356:
  %t18 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t18)  ; a Finalize propagated an exception
  unreachable
L3355:
  store ptr %t9, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t8)  ; propagates after finalization
  unreachable
L3345:
  ret void
}

define linkonce_odr void @sparrow__http__limits__bucket_maps__core__table__handle.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L3357
L3359:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L3358
L3357:
  invoke void @sparrow__http__limits__bucket_maps__core__table__finalize_s3247733943(ptr %t1)
          to label %L3361 unwind label %L3360
L3361:
  br label %L3362
L3360:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L3359
L3358:
  store i8 1, ptr @__finalize_failed
  br label %L3362
L3362:
  ret void
}

define linkonce_odr void @sparrow__http__limits__shard_array.initialize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca i64  ; elements this build has already initialized
  %t4 = alloca i32  ; finalization cursor
  %t5 = alloca ptr  ; elements this build has already initialized
  store ptr null, ptr %t5
  %t7 = alloca ptr
  %t11 = alloca i64  ; element index
  %t24 = alloca ptr
  %t32 = alloca i64  ; element index
  %t1 = getelementptr i8, ptr %0, i64 0
  store i64 0, ptr %t3
  store i32 1, ptr %t4
  store ptr %t1, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L3363
L3365:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L3364
L3363:
  %t12 = icmp uge i64 0, 16
  br i1 %t12, label %L3370, label %L3367, !prof !5  ; -> loop.exit / loop.init
L3367:
  store i64 0, ptr %t11
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3368
L3368:
  %t14 = load i64, ptr %t11
  %t15 = mul i64 %t14, 64
  %t16 = getelementptr i8, ptr %t1, i64 %t15
  invoke void @sparrow__http__limits__shard.initialize(ptr %t16)
          to label %L3371 unwind label %L3366
L3371:
  %t17 = add i64 %t14, 1
  store i64 %t17, ptr %t3
  br label %L3369
L3369:
  %t18 = add nuw i64 %t14, 1
  store i64 %t18, ptr %t11
  %t19 = icmp ult i64 %t18, 16
  br i1 %t19, label %L3368, label %L3370
L3370:
  br label %L3372
L3366:
  %t20 = landingpad { ptr, i32 }
          cleanup
  br label %L3365
L3364:
  %t21 = call i64 @__ada_current_exception()
  %t22 = load ptr, ptr @__reported_detail
  %t23 = call ptr @__ada_master_current()
  store ptr %t23, ptr %t24
  br label %L3373
L3375:
  %t25 = load ptr, ptr %t24
  call void @__ada_master_unwind(ptr %t25)
  br label %L3374
L3373:
  br label %L3377
L3377:
  %t26 = load i32, ptr %t4
  switch i32 %t26, label %L3378 [ i32 1, label %L3379 ]
L3379:
  store i32 0, ptr %t4
  %t27 = load ptr, ptr %t5
  %t28 = icmp ne ptr %t27, null
  br i1 %t28, label %L3380, label %L3377
L3380:
  store ptr null, ptr %t5
  %t29 = load i64, ptr %t3
  %t33 = sub i64 %t29, 1
  %t34 = icmp eq i64 %t29, 0
  br i1 %t34, label %L3384, label %L3381, !prof !5  ; -> loop.exit / loop.init
L3381:
  store i64 %t33, ptr %t32
  %iteration.mark.35 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3382
L3382:
  %t36 = load i64, ptr %t32
  %t37 = mul i64 %t36, 64
  %t38 = getelementptr i8, ptr %t27, i64 %t37
  invoke void @sparrow__http__limits__shard.finalize(ptr %t38)
          to label %L3385 unwind label %L3376
L3385:
  br label %L3383
L3383:
  %t39 = icmp eq i64 %t36, 0
  br i1 %t39, label %L3384, label %L3386  ; -> loop.exit / loop.inc
L3386:
  %t40 = sub nuw i64 %t36, 1
  store i64 %t40, ptr %t32
  br label %L3382
L3384:
  br label %L3377
L3376:
  %t41 = landingpad { ptr, i32 }
          cleanup
  br label %L3375
L3374:
  store i8 1, ptr @__finalize_failed
  br label %L3377
L3378:
  %t42 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L3387, label %L3388, !prof !0
L3387:
  br label %L3389
L3389:
  %t44 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t44)  ; a Finalize propagated an exception
  unreachable
L3388:
  store ptr %t22, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t21)  ; propagates after finalization
  unreachable
L3372:
  ret void
}

define linkonce_odr void @sparrow__http__limits__shard_array.finalize(ptr %0) {
entry:
  %t5 = alloca i64  ; element index
  %t1 = getelementptr i8, ptr %0, i64 0
  %t6 = sub i64 16, 1
  %t7 = icmp eq i64 16, 0
  br i1 %t7, label %L3393, label %L3390, !prof !5  ; -> loop.exit / loop.init
L3390:
  store i64 %t6, ptr %t5
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3391
L3391:
  %t9 = load i64, ptr %t5
  %t10 = mul i64 %t9, 64
  %t11 = getelementptr i8, ptr %t1, i64 %t10
  call void @sparrow__http__limits__shard.finalize(ptr %t11)
  br label %L3392
L3392:
  %t12 = icmp eq i64 %t9, 0
  br i1 %t12, label %L3393, label %L3394  ; -> loop.exit / loop.inc
L3394:
  %t13 = sub nuw i64 %t9, 1
  store i64 %t13, ptr %t5
  br label %L3391
L3393:
  ret void
}

define linkonce_odr void @sparrow__http__limits__shard.initialize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 48  ; Buckets
  call void @sparrow__http__limits__bucket_maps__core__map.initialize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__http__limits__shard.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 48  ; Buckets
  call void @sparrow__http__limits__bucket_maps__core__map.finalize(ptr %t2)
  ret void
}
declare {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__policy__pointer_s4134151818(ptr)  ; SEPARATE-boundary callee
declare ptr @sparrow__http__limits__bucket_maps__elements__policy__pointer_s2440070568(ptr)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__policy__copy_s3707480837({ptr, ptr})  ; SEPARATE-boundary callee
declare ptr @sparrow__http__limits__bucket_maps__elements__policy__copy_s2471457649(ptr)  ; SEPARATE-boundary callee
declare void @sparrow__http__limits__bucket_maps__core__table__dispose_s3341962273(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare i192 @sparrow__http__limits__bucket_maps__core__table__copy_s3614511375(ptr nonnull readonly dereferenceable(24))  ; SEPARATE-boundary callee
declare i8 @sparrow__http__limits__bucket_maps__core__equivalent_keys_s3429916118({ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare i32 @sparrow__http__limits__bucket_maps__core__search__hash_s2236311633({ptr, ptr})  ; SEPARATE-boundary callee
declare i8 @sparrow__http__limits__bucket_maps__core__search__equivalent_s3547704765({ptr, ptr}, ptr)  ; SEPARATE-boundary callee
declare void @sparrow__http__limits__bucket_maps__keys__policy__free_s4119221449(ptr nonnull)  ; SEPARATE-boundary callee
declare void @sparrow__http__limits__bucket_maps__elements__policy__free_s3745614618(ptr nonnull dereferenceable(8))  ; SEPARATE-boundary callee
declare ptr @sparrow__http__limits__bucket_maps__elements__policy__store_s4130521261(ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__http__limits__bucket_maps__keys__policy__store_s2990097545({ptr, ptr})  ; SEPARATE-boundary callee
declare i32 @sparrow__http__limits__bucket_maps__core__hash_s2236311633({ptr, ptr})  ; SEPARATE-boundary callee
declare i128 @sparrow__http__limits__bucket_maps__find_s3978473897(ptr nonnull readonly dereferenceable(16), {ptr, ptr})  ; SEPARATE-boundary callee
declare i32 @sparrow__http__limits__bucket_maps__length_s3375685480(ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
declare i128 @sparrow__http__limits__bucket_maps__element_s3093867488(ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
declare double @sparrow__ceiling_s2973613743(double)  ; SEPARATE-boundary callee
declare void @sparrow__http__limits__bucket_maps__insert_s2572138968(ptr nonnull dereferenceable(16), {ptr, ptr}, ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
declare void @sparrow__http__limits__bucket_maps__replace_element_s2703939120(ptr nonnull dereferenceable(16), ptr nonnull readonly dereferenceable(16), ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
declare i128 @sparrow__http__limits__bucket_maps__first_s2611233269(ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
declare i8 @sparrow__http__limits__bucket_maps__has_element_s3570158924(ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
declare i128 @sparrow__http__limits__bucket_maps__next_s3801477537(ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
declare void @sparrow__http__limits__bucket_maps__delete_s3222681567(ptr nonnull dereferenceable(16), ptr nonnull dereferenceable(16))  ; SEPARATE-boundary callee
declare void @sparrow__stores__take_s3819917755(ptr nonnull readonly dereferenceable(24), {ptr, ptr}, double, i32, ptr nonnull dereferenceable(1), ptr nonnull dereferenceable(4))  ; SEPARATE-boundary callee
@sparrow__http__text_plain = external global {ptr, ptr}  ; SEPARATE-boundary data
declare void @sparrow__http__routers__handle_s4241686456(ptr nonnull readonly dereferenceable(40), ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))  ; SEPARATE-boundary callee
declare void @sparrow__http__limits__limited_routes__answer_s2939092692(ptr nonnull readonly dereferenceable(76), ptr nonnull readonly dereferenceable(1651), ptr nonnull noalias dereferenceable(51))  ; SEPARATE-boundary callee
define linkonce_odr void @sparrow__http__limits__take_from_shards_s4026905166.link(ptr %__parent_frame, i64 %p0, {ptr, ptr} %p1, double %p2, i32 %p3, ptr nonnull noalias dereferenceable(1) %p4, ptr nonnull noalias dereferenceable(4) %p5) {
  tail call void @sparrow__http__limits__take_from_shards_s4026905166(i64 %p0, {ptr, ptr} %p1, double %p2, i32 %p3, ptr nonnull noalias dereferenceable(1) %p4, ptr nonnull noalias dereferenceable(4) %p5)
  ret void
}
define linkonce_odr {ptr, ptr} @sparrow__http__limits__client_key_s3234271069.link(ptr %__parent_frame, ptr nonnull readonly dereferenceable(1651) %p0) {
  %__r = tail call {ptr, ptr} @sparrow__http__limits__client_key_s3234271069(ptr nonnull readonly dereferenceable(1651) %p0)
  ret {ptr, ptr} %__r
}
define linkonce_odr void @sparrow__http__limits__limited_routes__run_s3868996537.link(ptr %__parent_frame, i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
  tail call void @sparrow__http__limits__limited_routes__run_s3868996537(i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2)
  ret void
}
!7 = !{i8 0, i8 3}
