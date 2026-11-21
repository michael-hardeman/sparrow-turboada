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
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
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

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"


@sparrow__encoding__empty = external global ptr

; External Ada subprogram declarations
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__to_bytes_s2392387959({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__from_unicode_s3598436260({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__encode_latin_1_s2709313561({ptr, ptr})
declare void @sparrow__encoding__decode_latin_1_s4118059809({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))
declare {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64)
declare void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr}, {ptr, ptr})
declare void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)
declare i64 @sparrow__encoding__query_value_s3594794341({ptr, ptr}, {ptr, ptr})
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

  ; [sparrow-templates-bindings.ads:19:4]
  ; CONST Top_Scope : i32
@sparrow__templates__bindings__top_scope = linkonce_odr constant i32 0

; ============================================================
; FUNCTION Named
  ; [sparrow-templates-bindings.adb:11:4]
; ============================================================
define i8 @sparrow__templates__bindings__named_s2343979423(ptr nonnull readonly nocapture dereferenceable(42) %p0, i32 %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %within_s12324 = alloca i32
  %name_s12325 = alloca {ptr, ptr}
  %t75 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2, label %L1, !prof !1  ; stack extent probe
L1:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2
L2:
  %item_s12323 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12324
  store {ptr, ptr} %p2, ptr %name_s12325
  ; [sparrow-templates-bindings.adb:12:54]
  ; RETURN from Named
  %t6 = getelementptr i8, ptr %item_s12323, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .Owner
  %t8 = load i32, ptr %within_s12324
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check5
Landthen_check5:
  br i1 %t11, label %Landthen_right3, label %Landthen_done4
Landthen_right3:
  %t13 = getelementptr i8, ptr %item_s12323, i64 4  ; field
  %t14 = load {ptr, ptr}, ptr %t13  ; .Name
  %t15 = inttoptr i64 0 to ptr
  %t17 = extractvalue {ptr, ptr} %t14, 0
  %t16 = icmp ne ptr %t17, %t15
  %t18 = zext i1 %t16 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_merge6
Landthen_merge6:
  br label %Landthen_done4
Landthen_done4:
  %t20 = phi i1 [ false, %Landthen_check5 ], [ %t19, %Landthen_merge6 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check9
Landthen_check9:
  br i1 %t22, label %Landthen_right7, label %Landthen_done8
Landthen_right7:
  %t24 = getelementptr i8, ptr %item_s12323, i64 4  ; field
  %t25 = load {ptr, ptr}, ptr %t24  ; .Name
  %a.data = extractvalue {ptr, ptr} %t25, 0
  %t28 = icmp eq ptr %a.data, null
  br i1 %t28, label %L10, label %L11, !prof !0
L10:
  br label %L12
L12:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; access check (null dereference)
  unreachable
L11:
  ; apply Str (type conversion)
  %t30 = load {ptr, ptr}, ptr %name_s12325
  %a.bounds = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t38 = icmp sle i32 %a1.first, %a1.last
  %t39 = icmp slt i32 %a1.first, 1
  %t40 = icmp sgt i32 %a1.first, 2147483647
  %t41 = or i1 %t39, %t40  ; low bound outside index subtype
  %t42 = icmp slt i32 %a1.last, 1
  %t43 = icmp sgt i32 %a1.last, 2147483647
  %t44 = or i1 %t42, %t43  ; high bound outside index subtype
  %t45 = or i1 %t41, %t44
  %t46 = and i1 %t38, %t45  ; non-null dim bound outside index subtype
  br i1 %t46, label %L13, label %L14, !prof !0
L13:
  br label %L12  ; array bound outside target index subtype
L14:
  %a.bounds.47 = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t52 = sext i32 %a1.first.49 to i64
  %t53 = sext i32 %a1.last.51 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %a.bounds.58 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = sext i32 %a1.first.60 to i64
  %t64 = sext i32 %a1.last.62 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %t69 = icmp eq i64 %t57, %t68
  %a.data.70 = extractvalue {ptr, ptr} %t25, 0
  %a.data.71 = extractvalue {ptr, ptr} %t30, 0
  %t72 = icmp eq i64 %t57, 0
  %t73 = icmp eq i64 %t68, 0
  %t74 = and i1 %t72, %t73
  store i1 %t69, ptr %t75
  br i1 %t69, label %L15, label %L16
L15:
  %t76 = call i32 @memcmp (ptr %a.data.70, ptr %a.data.71, i64 %t57)
  %t77 = icmp eq i32 %t76, 0
  store i1 %t77, ptr %t75
  br label %L16
L16:
  %t78 = load i1, ptr %t75
  %t79 = or i1 %t74, %t78
  %t80 = zext i1 %t79 to i8
  %t81 = icmp ne i8 %t80, 0
  br label %Landthen_merge17
Landthen_merge17:
  br label %Landthen_done8
Landthen_done8:
  %t82 = phi i1 [ false, %Landthen_check9 ], [ %t81, %Landthen_merge17 ]
  %t83 = zext i1 %t82 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t83
}


; ============================================================
; FUNCTION Find
  ; [sparrow-templates-bindings.adb:15:4]
; ============================================================
define i32 @sparrow__templates__bindings__find_s2846097496(ptr nonnull readonly nocapture dereferenceable(28) %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %within_s12328 = alloca i32
  %name_s12329 = alloca {ptr, ptr}
  %index_s12330 = alloca i32  ; loop parameter
  %this_s12327 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12328
  store {ptr, ptr} %p2, ptr %name_s12329
  ; [sparrow-templates-bindings.adb:16:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t5 = add i32 0, 1
  %t7 = getelementptr i8, ptr %this_s12327, i64 20  ; field
  %t8 = load i32, ptr %t7  ; .Total
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t5, %t8
  br i1 %Index.range.null, label %L23, label %L20, !prof !5  ; -> loop.exit / loop.init
L20:
  store i32 %t5, ptr %index_s12330
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L21
L21:
  %t11 = load i32, ptr %index_s12330
  ; [sparrow-templates-bindings.adb:17:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Named (function)
  %t13 = getelementptr i8, ptr %this_s12327, i64 4  ; field
  %t14 = load {ptr, ptr}, ptr %t13  ; .Items
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = icmp eq ptr %a.data, null
  br i1 %t21, label %L25, label %L26, !prof !0
L25:
  br label %L27
L27:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; access check (null dereference)
  unreachable
L26:
  %t23 = load i32, ptr %index_s12330
  %a.last = sext i32 %t23 to i64
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t25  ; index - first
  %t28 = sub i64 %t26, %t25
  %t29 = add i64 %t28, 1
  %t30 = icmp slt i64 %t29, 1
  %index.room = select i1 %t30, i64 0, i64 %t29  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L28, label %L29, !prof !0
L28:
  br label %L27  ; index check failed
L29:
  %t33 = sext i32 %t23 to i64
  %t34 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t33, %t34  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [42 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t37 = load i32, ptr %within_s12328
  %t38 = load {ptr, ptr}, ptr %name_s12329
  %t39 = call i8 @sparrow__templates__bindings__named_s2343979423(ptr %a.elt.addr, i32 %t37, {ptr, ptr} %t38)
  %t40 = icmp ne i8 %t39, 0
  br label %Landthen_check32
Landthen_check32:
  br i1 %t40, label %Landthen_right30, label %Landthen_done31
Landthen_right30:
  %t42 = getelementptr i8, ptr %this_s12327, i64 4  ; field
  %t43 = load {ptr, ptr}, ptr %t42  ; .Items
  %a.data.44 = extractvalue {ptr, ptr} %t43, 0
  %a.bounds.45 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = icmp eq ptr %a.data.44, null
  br i1 %t50, label %L33, label %L34, !prof !0
L33:
  br label %L27  ; access check (null dereference)
L34:
  %t51 = load i32, ptr %index_s12330
  %a.last.52 = sext i32 %t51 to i64
  %t53 = sext i32 %a1.first.47 to i64
  %t54 = sext i32 %a1.last.49 to i64
  %index.offset.55 = sub i64 %a.last.52, %t53  ; index - first
  %t56 = sub i64 %t54, %t53
  %t57 = add i64 %t56, 1
  %t58 = icmp slt i64 %t57, 1
  %index.room.59 = select i1 %t58, i64 0, i64 %t57  ; the elements
  %index.outside.60 = icmp uge i64 %index.offset.55, %index.room.59
  br i1 %index.outside.60, label %L35, label %L36, !prof !0
L35:
  br label %L27  ; index check failed
L36:
  %t61 = sext i32 %t51 to i64
  %t62 = sext i32 %a1.first.47 to i64
  %elt.offset.63 = sub nsw i64 %t61, %t62  ; index - A'FIRST
  %a.elt.addr.64 = getelementptr inbounds [42 x i8], ptr %a.data.44, i64 %elt.offset.63  ; &A (I) (composite component)
  %t65 = getelementptr i8, ptr %a.elt.addr.64, i64 20  ; field
  %t66 = load i8, ptr %t65  ; .Kind
  %t68 = icmp ne i8 %t66, 2
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br label %Landthen_merge37
Landthen_merge37:
  br label %Landthen_done31
Landthen_done31:
  %t71 = phi i1 [ false, %Landthen_check32 ], [ %t70, %Landthen_merge37 ]
  %t72 = zext i1 %t71 to i8
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L38, label %L39  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L38:
  ; [sparrow-templates-bindings.adb:18:13]
  ; RETURN from Find
  %t74 = load i32, ptr %index_s12330
  ret i32 %t74
L39:
  br label %L24
  ; -- END IF
L24:
  br label %L22
L22:
  %Index.at.last = icmp eq i32 %t11, %t8
  br i1 %Index.at.last, label %L23, label %L40  ; -> loop.exit / loop.inc
L40:
  %t76 = add nsw i32 %t11, 1
  store i32 %t76, ptr %index_s12330
  br label %L21
L23:
  ; [sparrow-templates-bindings.adb:21:7]
  ; RETURN from Find
  %t77 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t77
}


; ============================================================
; PROCEDURE Append
  ; [sparrow-templates-bindings.adb:24:4]
; ============================================================
define void @sparrow__templates__bindings__append_s3516572462(ptr nonnull noalias dereferenceable(28) %p0, ptr nonnull readonly nocapture dereferenceable(42) %p1) {
entry:
  %larger_s12334 = alloca {ptr, ptr}
  %t78 = alloca i64  ; element index
  %this_s12332 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12333 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-templates-bindings.adb:25:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12332, i64 4  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .Items
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp eq ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Lorelse_check46
Lorelse_check46:
  br i1 %t12, label %Lorelse_done45, label %Lorelse_right44
Lorelse_right44:
  %t14 = getelementptr i8, ptr %this_s12332, i64 20  ; field
  %t15 = load i32, ptr %t14  ; .Total
  %t18 = getelementptr i8, ptr %this_s12332, i64 4  ; field
  %t19 = load {ptr, ptr}, ptr %t18  ; .Items
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %t21 = icmp eq ptr %a.data, null
  br i1 %t21, label %L47, label %L48, !prof !0
L47:
  br label %L49
L49:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; access-to-object attribute prefix is null
  unreachable
L48:
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t26 = icmp eq i32 %t15, %a1.last
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Lorelse_merge50
Lorelse_merge50:
  br label %Lorelse_done45
Lorelse_done45:
  %t29 = phi i1 [ true, %Lorelse_check46 ], [ %t28, %Lorelse_merge50 ]
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L51, label %L52  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L51:
  ; [sparrow-templates-bindings.adb:26:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-templates-bindings.adb:27:13]
  ; CONST Larger : {ptr, ptr}
  ; [sparrow-templates-bindings.adb:28:39]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t34 = getelementptr i8, ptr %this_s12332, i64 4  ; field
  %t35 = load {ptr, ptr}, ptr %t34  ; .Items
  %t36 = inttoptr i64 0 to ptr
  %t38 = extractvalue {ptr, ptr} %t35, 0
  %t37 = icmp eq ptr %t38, %t36
  %t39 = zext i1 %t37 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L54, label %L55  ; IF expression condition
L54:
  %t41 = add i32 0, 32
  br label %L56
L56:
  br label %L53
L55:
  %t42 = add i32 0, 2
  %t45 = getelementptr i8, ptr %this_s12332, i64 4  ; field
  %t46 = load {ptr, ptr}, ptr %t45  ; .Items
  %a.data.47 = extractvalue {ptr, ptr} %t46, 0
  %t48 = icmp eq ptr %a.data.47, null
  br i1 %t48, label %L57, label %L58, !prof !0
L57:
  br label %L49  ; access-to-object attribute prefix is null
L58:
  %a.bounds.49 = extractvalue {ptr, ptr} %t46, 1
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t53 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t42, i32 %a1.last.51)
  %t54 = extractvalue {i32, i1} %t53, 0
  %t55 = extractvalue {i32, i1} %t53, 1
  br i1 %t55, label %L59, label %L60, !prof !0
L59:
  br label %L49  ; arithmetic overflow
L60:
  br label %L61
L61:
  br label %L53
L53:
  %t56 = phi i32 [ %t41, %L56 ], [ %t54, %L61 ]
  %t57 = icmp sgt i32 1, %t56
  br i1 %t57, label %L62, label %L63
L63:
  %t60 = icmp sge i32 1, 1
  %t61 = icmp sle i32 1, 2147483647
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L65, label %L64, !prof !1
L64:
  br label %L49  ; bound check
L65:
  %t65 = icmp sge i32 %t56, 1
  %t66 = icmp sle i32 %t56, 2147483647
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L67, label %L66, !prof !1
L66:
  br label %L49  ; bound check
L67:
  br label %L62
L62:
  %t68 = sext i32 1 to i64
  %t69 = sext i32 %t56 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 42  ; * element size
  %t75 = add i64 %t74, 8  ; the bounds lead the elements
  %t76 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__templates__bindings__binding_list_access, i64 %t75)  ; collection pool
  %t77 = getelementptr i8, ptr %t76, i64 8  ; past the bounds
  call void @llvm.memset.p0.i64(ptr %t77, i8 0, i64 %t74, i1 false)  ; array defaults
  %t80 = icmp uge i64 0, %t73
  br i1 %t80, label %L71, label %L68, !prof !5  ; -> loop.exit / loop.init
L68:
  store i64 0, ptr %t78
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L69
L69:
  %t82 = load i64, ptr %t78
  %t83 = mul i64 %t82, 42
  %t84 = getelementptr i8, ptr %t77, i64 %t83
  %t86 = getelementptr i8, ptr %t84, i64 0  ; Owner default
  store i32 0, ptr %t86
  %t88 = getelementptr i8, ptr %t84, i64 20  ; Kind default
  store i8 0, ptr %t88
  %t90 = getelementptr i8, ptr %t84, i64 37  ; Flag default
  store i8 0, ptr %t90
  %t92 = getelementptr i8, ptr %t84, i64 38  ; Child default
  store i32 0, ptr %t92
  %t93 = getelementptr i8, ptr %t84, i64 4  ; Name
  store {ptr, ptr} zeroinitializer, ptr %t93  ; access default = null
  %t94 = getelementptr i8, ptr %t84, i64 21  ; Text
  store {ptr, ptr} zeroinitializer, ptr %t94  ; access default = null
  br label %L70
L70:
  %t95 = add nuw i64 %t82, 1
  store i64 %t95, ptr %t78
  %t96 = icmp ult i64 %t95, %t73
  br i1 %t96, label %L69, label %L71
L71:
  %a1.first.addr = getelementptr inbounds i32, ptr %t76, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %t76, i32 1
  store i32 %t56, ptr %a1.last.addr.98
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t77, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t76, 1
  store {ptr, ptr} %fat, ptr %larger_s12334
  ; [sparrow-templates-bindings.adb:30:13]
  ; IF statement
  ; -- evaluate condition
  %t102 = getelementptr i8, ptr %this_s12332, i64 4  ; field
  %t103 = load {ptr, ptr}, ptr %t102  ; .Items
  %t104 = inttoptr i64 0 to ptr
  %t106 = extractvalue {ptr, ptr} %t103, 0
  %t105 = icmp ne ptr %t106, %t104
  %t107 = zext i1 %t105 to i8
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L73, label %L74  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L73:
  ; [sparrow-templates-bindings.adb:31:16]
  ; ASSIGN indexed/slice :=
  %t109 = load {ptr, ptr}, ptr %larger_s12334
  %a.data.110 = extractvalue {ptr, ptr} %t109, 0
  %a.bounds.111 = extractvalue {ptr, ptr} %t109, 1
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.111, i32 0
  %a1.first = load i32, ptr %a1.first.addr.112
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %a.bounds.111, i32 1
  %a1.last.115 = load i32, ptr %a1.last.addr.114
  %t116 = icmp eq ptr %a.data.110, null
  br i1 %t116, label %L75, label %L76, !prof !0
L75:
  br label %L49  ; access check (null dereference)
L76:
  %t117 = add i32 0, 1
  %t119 = getelementptr i8, ptr %this_s12332, i64 20  ; field
  %t120 = load i32, ptr %t119  ; .Total
  %t121 = sext i32 %t117 to i64
  %t122 = sext i32 %t120 to i64
  %t123 = sext i32 %a1.first to i64
  %t124 = sext i32 %a1.last.115 to i64
  %t125 = icmp slt i64 %t121, %t123
  %t126 = icmp sgt i64 %t121, %t124
  %t127 = or i1 %t125, %t126
  %t128 = icmp slt i64 %t122, %t123
  %t129 = or i1 %t127, %t128
  %t130 = icmp sgt i64 %t122, %t124
  %t131 = or i1 %t129, %t130
  %t132 = icmp sle i64 %t121, %t122
  %t133 = and i1 %t131, %t132
  br i1 %t133, label %L77, label %L78, !prof !0
L77:
  br label %L49  ; slice bound outside array
L78:
  %t134 = sub i64 %t121, %t123  ; slice start - array low
  %t135 = sext i64 %t121 to i128
  %t136 = sext i64 %t122 to i128
  %t137 = sub i128 %t136, %t135
  %t138 = add i128 %t137, 1
  %t139 = icmp sgt i128 %t135, %t136
  %t140 = select i1 %t139, i128 0, i128 %t138
  %t141 = trunc i128 %t140 to i64
  %t143 = getelementptr i8, ptr %this_s12332, i64 4  ; field
  %t144 = load {ptr, ptr}, ptr %t143  ; .Items
  %a.data.145 = extractvalue {ptr, ptr} %t144, 0
  %a.bounds.146 = extractvalue {ptr, ptr} %t144, 1
  %a1.first.addr.147 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  %a1.first.148 = load i32, ptr %a1.first.addr.147
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  %a1.last.150 = load i32, ptr %a1.last.addr.149
  %t151 = icmp eq ptr %a.data.145, null
  br i1 %t151, label %L79, label %L80, !prof !0
L79:
  br label %L49  ; access check (null dereference)
L80:
  %t152 = add i32 0, 1
  %t154 = getelementptr i8, ptr %this_s12332, i64 20  ; field
  %t155 = load i32, ptr %t154  ; .Total
  %t156 = sext i32 %t152 to i64
  %t157 = sext i32 %t155 to i64
  %t158 = sext i32 %a1.first.148 to i64
  %t159 = sext i32 %a1.last.150 to i64
  %t160 = icmp slt i64 %t156, %t158
  %t161 = icmp sgt i64 %t156, %t159
  %t162 = or i1 %t160, %t161
  %t163 = icmp slt i64 %t157, %t158
  %t164 = or i1 %t162, %t163
  %t165 = icmp sgt i64 %t157, %t159
  %t166 = or i1 %t164, %t165
  %t167 = icmp sle i64 %t156, %t157
  %t168 = and i1 %t166, %t167
  br i1 %t168, label %L81, label %L82, !prof !0
L81:
  br label %L49  ; slice bound outside array
L82:
  %t169 = sub i64 %t156, %t158  ; slice start - array low
  %t170 = sext i64 %t156 to i128
  %t171 = sext i64 %t157 to i128
  %t172 = sub i128 %t171, %t170
  %t173 = add i128 %t172, 1
  %t174 = icmp sgt i128 %t170, %t171
  %t175 = select i1 %t174, i128 0, i128 %t173
  %t176 = trunc i128 %t175 to i64
  %t177 = icmp ne i64 %t176, %t141
  br i1 %t177, label %L83, label %L84, !prof !0
L83:
  br label %L49  ; length check failed
L84:
  %a.elt.addr = getelementptr inbounds [42 x i8], ptr %a.data.110, i64 %t134  ; &A (component)
  %a.elt.addr.179 = getelementptr inbounds [42 x i8], ptr %a.data.145, i64 %t169  ; &A (component)
  %t180 = mul i64 %t141, 42  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.179, i64 %t180, i1 false)
  ; [sparrow-templates-bindings.adb:32:16]
  ; CALL Free
  ; apply Free (procedure)
  %t182 = getelementptr i8, ptr %this_s12332, i64 4  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.183 = load {ptr, ptr}, ptr %t182
  %a.data.184 = extractvalue {ptr, ptr} %fat.183, 0
  %t185 = icmp eq ptr %a.data.184, null
  br i1 %t185, label %L85, label %L86
L86:
  %a.bounds.186 = extractvalue {ptr, ptr} %fat.183, 1
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.186, i32 0
  %a1.first.188 = load i32, ptr %a1.first.addr.187
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.186, i32 1
  %a1.last.190 = load i32, ptr %a1.last.addr.189
  %t191 = sext i32 %a1.first.188 to i64
  %t192 = sext i32 %a1.last.190 to i64
  %t193 = sub i64 %t192, %t191
  %t194 = add i64 %t193, 1
  %t195 = icmp sgt i64 %t191, %t192
  %t196 = select i1 %t195, i64 0, i64 %t194
  %t197 = icmp slt i64 %t196, 0
  %t198 = select i1 %t197, i64 0, i64 %t196
  %t199 = mul i64 %t198, 42  ; * element size
  %t200 = add i64 %t199, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__templates__bindings__binding_list_access, ptr %a.bounds.186, i64 %t200)
  br label %L85
L85:
  store {ptr, ptr} zeroinitializer, ptr %t182
  br label %L72
L74:
  br label %L72
  ; -- END IF
L72:
  ; [sparrow-templates-bindings.adb:34:13]
  ; ASSIGN .Items :=
  %t202 = getelementptr i8, ptr %this_s12332, i64 4  ; field
  %t203 = load {ptr, ptr}, ptr %larger_s12334
  store {ptr, ptr} %t203, ptr %t202  ; assignment
  br label %L43
L52:
  br label %L43
  ; -- END IF
L43:
  ; [sparrow-templates-bindings.adb:37:7]
  ; ASSIGN .Total :=
  %t205 = getelementptr i8, ptr %this_s12332, i64 20  ; field
  %t207 = getelementptr i8, ptr %this_s12332, i64 20  ; field
  %t208 = load i32, ptr %t207  ; .Total
  %t209 = add i32 0, 1
  %t211 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t208, i32 %t209)
  %t212 = extractvalue {i32, i1} %t211, 0
  %t213 = extractvalue {i32, i1} %t211, 1
  br i1 %t213, label %L87, label %L88, !prof !0
L87:
  br label %L49  ; arithmetic overflow
L88:
  %t216 = icmp sge i32 %t212, 0
  %t217 = icmp sle i32 %t212, 2147483647
  %t218 = and i1 %t216, %t217
  br i1 %t218, label %L90, label %L89, !prof !1
L89:
  br label %L49  ; bound check
L90:
  store i32 %t212, ptr %t205  ; assignment
  ; [sparrow-templates-bindings.adb:38:7]
  ; ASSIGN indexed/slice :=
  %t220 = getelementptr i8, ptr %this_s12332, i64 4  ; field
  %t221 = load {ptr, ptr}, ptr %t220  ; .Items
  %a.data.222 = extractvalue {ptr, ptr} %t221, 0
  %a.bounds.223 = extractvalue {ptr, ptr} %t221, 1
  %a1.first.addr.224 = getelementptr inbounds i32, ptr %a.bounds.223, i32 0
  %a1.first.225 = load i32, ptr %a1.first.addr.224
  %a1.last.addr.226 = getelementptr inbounds i32, ptr %a.bounds.223, i32 1
  %a1.last.227 = load i32, ptr %a1.last.addr.226
  %t228 = icmp eq ptr %a.data.222, null
  br i1 %t228, label %L91, label %L92, !prof !0
L91:
  br label %L49  ; access check (null dereference)
L92:
  %t230 = getelementptr i8, ptr %this_s12332, i64 20  ; field
  %t231 = load i32, ptr %t230  ; .Total
  %a.last = sext i32 %t231 to i64
  %t233 = sext i32 %a1.first.225 to i64
  %t234 = sext i32 %a1.last.227 to i64
  %index.offset = sub i64 %a.last, %t233  ; index - first
  %t236 = sub i64 %t234, %t233
  %t237 = add i64 %t236, 1
  %t238 = icmp slt i64 %t237, 1
  %index.room = select i1 %t238, i64 0, i64 %t237  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L93, label %L94, !prof !0
L93:
  br label %L49  ; index check failed
L94:
  %t241 = sext i32 %t231 to i64
  %t242 = sext i32 %a1.first.225 to i64
  %elt.offset = sub nsw i64 %t241, %t242  ; index - A'FIRST
  %a.elt.addr.244 = getelementptr inbounds [42 x i8], ptr %a.data.222, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.244, ptr %item_s12333, i64 42, i1 false)
  ret void
}


; ============================================================
; PROCEDURE Forget
  ; [sparrow-templates-bindings.adb:42:4]
; ============================================================
define void @sparrow__templates__bindings__forget_s3085687723(ptr nonnull noalias dereferenceable(28) %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %within_s12337 = alloca i32
  %name_s12338 = alloca {ptr, ptr}
  %kept_s12339 = alloca i32
  %index_s12340 = alloca i32  ; loop parameter
  %t67 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t95 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L96, label %L95, !prof !1  ; stack extent probe
L95:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L96
L96:
  %this_s12336 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12337
  store {ptr, ptr} %p2, ptr %name_s12338
  ; [sparrow-templates-bindings.adb:43:7]
  ; VAR Kept : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %kept_s12339
  ; [sparrow-templates-bindings.adb:45:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t6 = add i32 0, 1
  %t8 = getelementptr i8, ptr %this_s12336, i64 20  ; field
  %t9 = load i32, ptr %t8  ; .Total
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t6, %t9
  br i1 %Index.range.null, label %L100, label %L97, !prof !5  ; -> loop.exit / loop.init
L97:
  store i32 %t6, ptr %index_s12340
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L98
L98:
  %t12 = load i32, ptr %index_s12340
  ; [sparrow-templates-bindings.adb:46:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Named (function)
  %t14 = getelementptr i8, ptr %this_s12336, i64 4  ; field
  %t15 = load {ptr, ptr}, ptr %t14  ; .Items
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = icmp eq ptr %a.data, null
  br i1 %t22, label %L102, label %L103, !prof !0
L102:
  br label %L104
L104:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; access check (null dereference)
  unreachable
L103:
  %t24 = load i32, ptr %index_s12340
  %a.last = sext i32 %t24 to i64
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t26  ; index - first
  %t29 = sub i64 %t27, %t26
  %t30 = add i64 %t29, 1
  %t31 = icmp slt i64 %t30, 1
  %index.room = select i1 %t31, i64 0, i64 %t30  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L105, label %L106, !prof !0
L105:
  br label %L104  ; index check failed
L106:
  %t34 = sext i32 %t24 to i64
  %t35 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t34, %t35  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [42 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t38 = load i32, ptr %within_s12337
  %t39 = load {ptr, ptr}, ptr %name_s12338
  %t40 = call i8 @sparrow__templates__bindings__named_s2343979423(ptr %a.elt.addr, i32 %t38, {ptr, ptr} %t39)
  %t41 = icmp ne i8 %t40, 0
  br i1 %t41, label %L107, label %L108  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L107:
  ; [sparrow-templates-bindings.adb:47:13]
  ; CALL Free
  ; apply Free (procedure)
  %t43 = getelementptr i8, ptr %this_s12336, i64 4  ; field
  %t44 = load {ptr, ptr}, ptr %t43  ; .Items
  %a.data.45 = extractvalue {ptr, ptr} %t44, 0
  %a.bounds.46 = extractvalue {ptr, ptr} %t44, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %t51 = icmp eq ptr %a.data.45, null
  br i1 %t51, label %L109, label %L110, !prof !0
L109:
  br label %L104  ; access check (null dereference)
L110:
  %t52 = load i32, ptr %index_s12340
  %a.last.53 = sext i32 %t52 to i64
  %t54 = sext i32 %a1.first.48 to i64
  %t55 = sext i32 %a1.last.50 to i64
  %index.offset.56 = sub i64 %a.last.53, %t54  ; index - first
  %t57 = sub i64 %t55, %t54
  %t58 = add i64 %t57, 1
  %t59 = icmp slt i64 %t58, 1
  %index.room.60 = select i1 %t59, i64 0, i64 %t58  ; the elements
  %index.outside.61 = icmp uge i64 %index.offset.56, %index.room.60
  br i1 %index.outside.61, label %L111, label %L112, !prof !0
L111:
  br label %L104  ; index check failed
L112:
  %t62 = sext i32 %t52 to i64
  %t63 = sext i32 %a1.first.48 to i64
  %elt.offset.64 = sub nsw i64 %t62, %t63  ; index - A'FIRST
  %a.elt.addr.65 = getelementptr inbounds [42 x i8], ptr %a.data.45, i64 %elt.offset.64  ; &A (I) (composite component)
  %t66 = getelementptr i8, ptr %a.elt.addr.65, i64 4  ; field
  %t68 = load {ptr, ptr}, ptr %t66
  store {ptr, ptr} %t68, ptr %t67  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t67)
  %t69 = load {ptr, ptr}, ptr %t67  ; copy-out
  store {ptr, ptr} %t69, ptr %t66  ; OUT param copy-back
  ; [sparrow-templates-bindings.adb:48:13]
  ; CALL Free
  ; apply Free (procedure)
  %t71 = getelementptr i8, ptr %this_s12336, i64 4  ; field
  %t72 = load {ptr, ptr}, ptr %t71  ; .Items
  %a.data.73 = extractvalue {ptr, ptr} %t72, 0
  %a.bounds.74 = extractvalue {ptr, ptr} %t72, 1
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %a.bounds.74, i32 0
  %a1.first.76 = load i32, ptr %a1.first.addr.75
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.74, i32 1
  %a1.last.78 = load i32, ptr %a1.last.addr.77
  %t79 = icmp eq ptr %a.data.73, null
  br i1 %t79, label %L113, label %L114, !prof !0
L113:
  br label %L104  ; access check (null dereference)
L114:
  %t80 = load i32, ptr %index_s12340
  %a.last.81 = sext i32 %t80 to i64
  %t82 = sext i32 %a1.first.76 to i64
  %t83 = sext i32 %a1.last.78 to i64
  %index.offset.84 = sub i64 %a.last.81, %t82  ; index - first
  %t85 = sub i64 %t83, %t82
  %t86 = add i64 %t85, 1
  %t87 = icmp slt i64 %t86, 1
  %index.room.88 = select i1 %t87, i64 0, i64 %t86  ; the elements
  %index.outside.89 = icmp uge i64 %index.offset.84, %index.room.88
  br i1 %index.outside.89, label %L115, label %L116, !prof !0
L115:
  br label %L104  ; index check failed
L116:
  %t90 = sext i32 %t80 to i64
  %t91 = sext i32 %a1.first.76 to i64
  %elt.offset.92 = sub nsw i64 %t90, %t91  ; index - A'FIRST
  %a.elt.addr.93 = getelementptr inbounds [42 x i8], ptr %a.data.73, i64 %elt.offset.92  ; &A (I) (composite component)
  %t94 = getelementptr i8, ptr %a.elt.addr.93, i64 21  ; field
  %t96 = load {ptr, ptr}, ptr %t94
  store {ptr, ptr} %t96, ptr %t95  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t95)
  %t97 = load {ptr, ptr}, ptr %t95  ; copy-out
  store {ptr, ptr} %t97, ptr %t94  ; OUT param copy-back
  br label %L101
L108:
  ; -- ELSE branch
  ; [sparrow-templates-bindings.adb:50:13]
  ; ASSIGN Kept :=
  %t98 = load i32, ptr %kept_s12339
  %t99 = add i32 0, 1
  %t101 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t98, i32 %t99)
  %t102 = extractvalue {i32, i1} %t101, 0
  %t103 = extractvalue {i32, i1} %t101, 1
  br i1 %t103, label %L117, label %L118, !prof !0
L117:
  br label %L104  ; arithmetic overflow
L118:
  %t107 = icmp sge i32 %t102, 0
  %t108 = icmp sle i32 %t102, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L120, label %L119, !prof !1
L119:
  br label %L104  ; bound check
L120:
  store i32 %t102, ptr %kept_s12339  ; assignment
  ; [sparrow-templates-bindings.adb:51:13]
  ; ASSIGN indexed/slice :=
  %t111 = getelementptr i8, ptr %this_s12336, i64 4  ; field
  %t112 = load {ptr, ptr}, ptr %t111  ; .Items
  %a.data.113 = extractvalue {ptr, ptr} %t112, 0
  %a.bounds.114 = extractvalue {ptr, ptr} %t112, 1
  %a1.first.addr.115 = getelementptr inbounds i32, ptr %a.bounds.114, i32 0
  %a1.first.116 = load i32, ptr %a1.first.addr.115
  %a1.last.addr.117 = getelementptr inbounds i32, ptr %a.bounds.114, i32 1
  %a1.last.118 = load i32, ptr %a1.last.addr.117
  %t119 = icmp eq ptr %a.data.113, null
  br i1 %t119, label %L121, label %L122, !prof !0
L121:
  br label %L104  ; access check (null dereference)
L122:
  %t120 = load i32, ptr %kept_s12339
  %a.last.121 = sext i32 %t120 to i64
  %t122 = sext i32 %a1.first.116 to i64
  %t123 = sext i32 %a1.last.118 to i64
  %index.offset.124 = sub i64 %a.last.121, %t122  ; index - first
  %t125 = sub i64 %t123, %t122
  %t126 = add i64 %t125, 1
  %t127 = icmp slt i64 %t126, 1
  %index.room.128 = select i1 %t127, i64 0, i64 %t126  ; the elements
  %index.outside.129 = icmp uge i64 %index.offset.124, %index.room.128
  br i1 %index.outside.129, label %L123, label %L124, !prof !0
L123:
  br label %L104  ; index check failed
L124:
  %t130 = sext i32 %t120 to i64
  %t131 = sext i32 %a1.first.116 to i64
  %elt.offset.132 = sub nsw i64 %t130, %t131  ; index - A'FIRST
  %a.elt.addr.133 = getelementptr inbounds [42 x i8], ptr %a.data.113, i64 %elt.offset.132  ; &A (I) (composite component)
  %t135 = getelementptr i8, ptr %this_s12336, i64 4  ; field
  %t136 = load {ptr, ptr}, ptr %t135  ; .Items
  %a.data.137 = extractvalue {ptr, ptr} %t136, 0
  %a.bounds.138 = extractvalue {ptr, ptr} %t136, 1
  %a1.first.addr.139 = getelementptr inbounds i32, ptr %a.bounds.138, i32 0
  %a1.first.140 = load i32, ptr %a1.first.addr.139
  %a1.last.addr.141 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  %a1.last.142 = load i32, ptr %a1.last.addr.141
  %t143 = icmp eq ptr %a.data.137, null
  br i1 %t143, label %L125, label %L126, !prof !0
L125:
  br label %L104  ; access check (null dereference)
L126:
  %t144 = load i32, ptr %index_s12340
  %a.last.145 = sext i32 %t144 to i64
  %t146 = sext i32 %a1.first.140 to i64
  %t147 = sext i32 %a1.last.142 to i64
  %index.offset.148 = sub i64 %a.last.145, %t146  ; index - first
  %t149 = sub i64 %t147, %t146
  %t150 = add i64 %t149, 1
  %t151 = icmp slt i64 %t150, 1
  %index.room.152 = select i1 %t151, i64 0, i64 %t150  ; the elements
  %index.outside.153 = icmp uge i64 %index.offset.148, %index.room.152
  br i1 %index.outside.153, label %L127, label %L128, !prof !0
L127:
  br label %L104  ; index check failed
L128:
  %t154 = sext i32 %t144 to i64
  %t155 = sext i32 %a1.first.140 to i64
  %elt.offset.156 = sub nsw i64 %t154, %t155  ; index - A'FIRST
  %a.elt.addr.157 = getelementptr inbounds [42 x i8], ptr %a.data.137, i64 %elt.offset.156  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.133, ptr %a.elt.addr.157, i64 42, i1 false)
  br label %L101
  ; -- END IF
L101:
  br label %L99
L99:
  %Index.at.last = icmp eq i32 %t12, %t9
  br i1 %Index.at.last, label %L100, label %L129  ; -> loop.exit / loop.inc
L129:
  %t160 = add nsw i32 %t12, 1
  store i32 %t160, ptr %index_s12340
  br label %L98
L100:
  ; [sparrow-templates-bindings.adb:54:7]
  ; ASSIGN .Total :=
  %t162 = getelementptr i8, ptr %this_s12336, i64 20  ; field
  %t163 = load i32, ptr %kept_s12339
  store i32 %t163, ptr %t162  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Set
  ; [sparrow-templates-bindings.adb:57:4]
; ============================================================
define void @sparrow__templates__bindings__set_s3370489537(ptr nonnull noalias dereferenceable(28) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i32 %p3) {
entry:
  %name_s12342 = alloca {ptr, ptr}
  %value_s12343 = alloca {ptr, ptr}
  %within_s12344 = alloca i32
  %t9 = alloca [42 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L131, label %L130, !prof !1  ; stack extent probe
L130:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L131
L131:
  %this_s12341 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12342
  store {ptr, ptr} %p2, ptr %value_s12343
  store i32 %p3, ptr %within_s12344
  ; [sparrow-templates-bindings.adb:59:7]
  ; CALL Forget
  ; apply Forget (procedure)
  %t6 = load i32, ptr %within_s12344
  %t7 = load {ptr, ptr}, ptr %name_s12342
  call void @sparrow__templates__bindings__forget_s3085687723(ptr %this_s12341, i32 %t6, {ptr, ptr} %t7)
  ; [sparrow-templates-bindings.adb:60:7]
  ; CALL Append
  ; apply Append (procedure)
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t11 = load i32, ptr %within_s12344
  store i32 %t11, ptr %t10
  %t12 = getelementptr i8, ptr %t9, i64 4  ; field
  ; apply Str (type conversion)
  %t13 = load {ptr, ptr}, ptr %name_s12342
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = icmp sle i32 %a1.first, %a1.last
  %t22 = icmp slt i32 %a1.first, 1
  %t23 = icmp sgt i32 %a1.first, 2147483647
  %t24 = or i1 %t22, %t23  ; low bound outside index subtype
  %t25 = icmp slt i32 %a1.last, 1
  %t26 = icmp sgt i32 %a1.last, 2147483647
  %t27 = or i1 %t25, %t26  ; high bound outside index subtype
  %t28 = or i1 %t24, %t27
  %t29 = and i1 %t21, %t28  ; non-null dim bound outside index subtype
  br i1 %t29, label %L132, label %L133, !prof !0
L132:
  br label %L134
L134:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; array bound outside target index subtype
  unreachable
L133:
  %a.bounds.31 = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %t36 = icmp sgt i32 %a1.first.33, %a1.last.35
  br i1 %t36, label %L135, label %L136
L136:
  %t39 = icmp sge i32 %a1.first.33, 1
  %t40 = icmp sle i32 %a1.first.33, 2147483647
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L138, label %L137, !prof !1
L137:
  br label %L134  ; bound check
L138:
  %t44 = icmp sge i32 %a1.last.35, 1
  %t45 = icmp sle i32 %a1.last.35, 2147483647
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L140, label %L139, !prof !1
L139:
  br label %L134  ; bound check
L140:
  br label %L135
L135:
  %t47 = sext i32 %a1.first.33 to i64
  %t48 = sext i32 %a1.last.35 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %a.data = extractvalue {ptr, ptr} %t13, 0
  %t54 = add i64 %t52, 8  ; the bounds lead the elements
  %t55 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t54)  ; collection pool
  %t56 = getelementptr i8, ptr %t55, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %a.data, i64 %t52, i1 false)
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %t55, i32 0
  store i32 %a1.first.33, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %t55, i32 1
  store i32 %a1.last.35, ptr %a1.last.addr.58
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t55, 1
  store {ptr, ptr} %fat, ptr %t12
  %t61 = getelementptr i8, ptr %t9, i64 20  ; field
  store i8 0, ptr %t61
  %t63 = getelementptr i8, ptr %t9, i64 21  ; field
  ; apply Str (type conversion)
  %t64 = load {ptr, ptr}, ptr %value_s12343
  %a.bounds.65 = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %t72 = icmp sle i32 %a1.first.67, %a1.last.69
  %t73 = icmp slt i32 %a1.first.67, 1
  %t74 = icmp sgt i32 %a1.first.67, 2147483647
  %t75 = or i1 %t73, %t74  ; low bound outside index subtype
  %t76 = icmp slt i32 %a1.last.69, 1
  %t77 = icmp sgt i32 %a1.last.69, 2147483647
  %t78 = or i1 %t76, %t77  ; high bound outside index subtype
  %t79 = or i1 %t75, %t78
  %t80 = and i1 %t72, %t79  ; non-null dim bound outside index subtype
  br i1 %t80, label %L141, label %L142, !prof !0
L141:
  br label %L134  ; array bound outside target index subtype
L142:
  %a.bounds.81 = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t86 = icmp sgt i32 %a1.first.83, %a1.last.85
  br i1 %t86, label %L143, label %L144
L144:
  %t89 = icmp sge i32 %a1.first.83, 1
  %t90 = icmp sle i32 %a1.first.83, 2147483647
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L146, label %L145, !prof !1
L145:
  br label %L134  ; bound check
L146:
  %t94 = icmp sge i32 %a1.last.85, 1
  %t95 = icmp sle i32 %a1.last.85, 2147483647
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L148, label %L147, !prof !1
L147:
  br label %L134  ; bound check
L148:
  br label %L143
L143:
  %t97 = sext i32 %a1.first.83 to i64
  %t98 = sext i32 %a1.last.85 to i64
  %t99 = sub i64 %t98, %t97
  %t100 = add i64 %t99, 1
  %t101 = icmp sgt i64 %t97, %t98
  %t102 = select i1 %t101, i64 0, i64 %t100
  %a.data.103 = extractvalue {ptr, ptr} %t64, 0
  %t104 = add i64 %t102, 8  ; the bounds lead the elements
  %t105 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t104)  ; collection pool
  %t106 = getelementptr i8, ptr %t105, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t106, ptr %a.data.103, i64 %t102, i1 false)
  %a1.first.addr.107 = getelementptr inbounds i32, ptr %t105, i32 0
  store i32 %a1.first.83, ptr %a1.first.addr.107
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %t105, i32 1
  store i32 %a1.last.85, ptr %a1.last.addr.108
  %fat.data.109 = insertvalue {ptr, ptr} undef, ptr %t106, 0
  %fat.110 = insertvalue {ptr, ptr} %fat.data.109, ptr %t105, 1
  store {ptr, ptr} %fat.110, ptr %t63
  %t111 = getelementptr i8, ptr %t9, i64 37  ; field
  store i8 0, ptr %t111
  %t113 = getelementptr i8, ptr %t9, i64 38  ; field
  store i32 0, ptr %t113
  call void @sparrow__templates__bindings__append_s3516572462(ptr %this_s12341, ptr %t9)
  ret void
}


; ============================================================
; PROCEDURE Set
  ; [sparrow-templates-bindings.adb:64:4]
; ============================================================
define void @sparrow__templates__bindings__set_s3132247916(ptr nonnull noalias dereferenceable(28) %p0, {ptr, ptr} %p1, i64 %p2, i32 %p3) {
entry:
  %name_s12346 = alloca {ptr, ptr}
  %value_s12347 = alloca i64
  %within_s12348 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L150, label %L149, !prof !1  ; stack extent probe
L149:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L150
L150:
  %this_s12345 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12346
  store i64 %p2, ptr %value_s12347
  store i32 %p3, ptr %within_s12348
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-templates-bindings.adb:67:7]
  ; CALL Set
  ; apply Set (procedure)
  %t8 = load {ptr, ptr}, ptr %name_s12346
  ; apply To_UTF8 (function)
  ; apply Decimal_Image (function)
  %t9 = load i64, ptr %value_s12347
  %t10 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t9)
  %t11 = call {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr} %t10)
  %t12 = load i32, ptr %within_s12348
  call void @sparrow__templates__bindings__set_s3370489537(ptr %this_s12345, {ptr, ptr} %t8, {ptr, ptr} %t11, i32 %t12)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Set
  ; [sparrow-templates-bindings.adb:70:4]
; ============================================================
define void @sparrow__templates__bindings__set_s3984935922(ptr nonnull noalias dereferenceable(28) %p0, {ptr, ptr} %p1, i8 %p2, i32 %p3) {
entry:
  %name_s12350 = alloca {ptr, ptr}
  %value_s12351 = alloca i8
  %within_s12352 = alloca i32
  %t9 = alloca [42 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L152, label %L151, !prof !1  ; stack extent probe
L151:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L152
L152:
  %this_s12349 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12350
  store i8 %p2, ptr %value_s12351
  store i32 %p3, ptr %within_s12352
  ; [sparrow-templates-bindings.adb:72:7]
  ; CALL Forget
  ; apply Forget (procedure)
  %t6 = load i32, ptr %within_s12352
  %t7 = load {ptr, ptr}, ptr %name_s12350
  call void @sparrow__templates__bindings__forget_s3085687723(ptr %this_s12349, i32 %t6, {ptr, ptr} %t7)
  ; [sparrow-templates-bindings.adb:73:7]
  ; CALL Append
  ; apply Append (procedure)
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t11 = load i32, ptr %within_s12352
  store i32 %t11, ptr %t10
  %t12 = getelementptr i8, ptr %t9, i64 4  ; field
  ; apply Str (type conversion)
  %t13 = load {ptr, ptr}, ptr %name_s12350
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = icmp sle i32 %a1.first, %a1.last
  %t22 = icmp slt i32 %a1.first, 1
  %t23 = icmp sgt i32 %a1.first, 2147483647
  %t24 = or i1 %t22, %t23  ; low bound outside index subtype
  %t25 = icmp slt i32 %a1.last, 1
  %t26 = icmp sgt i32 %a1.last, 2147483647
  %t27 = or i1 %t25, %t26  ; high bound outside index subtype
  %t28 = or i1 %t24, %t27
  %t29 = and i1 %t21, %t28  ; non-null dim bound outside index subtype
  br i1 %t29, label %L153, label %L154, !prof !0
L153:
  br label %L155
L155:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; array bound outside target index subtype
  unreachable
L154:
  %a.bounds.31 = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %t36 = icmp sgt i32 %a1.first.33, %a1.last.35
  br i1 %t36, label %L156, label %L157
L157:
  %t39 = icmp sge i32 %a1.first.33, 1
  %t40 = icmp sle i32 %a1.first.33, 2147483647
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L159, label %L158, !prof !1
L158:
  br label %L155  ; bound check
L159:
  %t44 = icmp sge i32 %a1.last.35, 1
  %t45 = icmp sle i32 %a1.last.35, 2147483647
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L161, label %L160, !prof !1
L160:
  br label %L155  ; bound check
L161:
  br label %L156
L156:
  %t47 = sext i32 %a1.first.33 to i64
  %t48 = sext i32 %a1.last.35 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %a.data = extractvalue {ptr, ptr} %t13, 0
  %t54 = add i64 %t52, 8  ; the bounds lead the elements
  %t55 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t54)  ; collection pool
  %t56 = getelementptr i8, ptr %t55, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %a.data, i64 %t52, i1 false)
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %t55, i32 0
  store i32 %a1.first.33, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %t55, i32 1
  store i32 %a1.last.35, ptr %a1.last.addr.58
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t55, 1
  store {ptr, ptr} %fat, ptr %t12
  %t61 = getelementptr i8, ptr %t9, i64 20  ; field
  store i8 1, ptr %t61
  %t63 = getelementptr i8, ptr %t9, i64 37  ; field
  %t64 = load i8, ptr %value_s12351
  store i8 %t64, ptr %t63
  %t65 = getelementptr i8, ptr %t9, i64 21  ; Text
  store {ptr, ptr} zeroinitializer, ptr %t65  ; access default = null
  %t66 = getelementptr i8, ptr %t9, i64 38  ; field
  store i32 0, ptr %t66
  call void @sparrow__templates__bindings__append_s3516572462(ptr %this_s12349, ptr %t9)
  ret void
}


; ============================================================
; FUNCTION Add_Item
  ; [sparrow-templates-bindings.adb:77:4]
; ============================================================
define i32 @sparrow__templates__bindings__add_item_s2652999963(ptr nonnull noalias dereferenceable(28) %p0, {ptr, ptr} %p1, i32 %p2) {
entry:
  %name_s12354 = alloca {ptr, ptr}
  %within_s12355 = alloca i32
  %existing_s12356 = alloca i32
  %t34 = alloca [42 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L163, label %L162, !prof !1  ; stack extent probe
L162:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L163
L163:
  %this_s12353 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12354
  store i32 %p2, ptr %within_s12355
  ; [sparrow-templates-bindings.adb:78:7]
  ; CONST Existing : i32
  ; apply Find (function)
  %t6 = load i32, ptr %within_s12355
  %t7 = load {ptr, ptr}, ptr %name_s12354
  %t8 = call i32 @sparrow__templates__bindings__find_s2846097496(ptr %this_s12353, i32 %t6, {ptr, ptr} %t7)
  store i32 %t8, ptr %existing_s12356
  ; [sparrow-templates-bindings.adb:80:7]
  ; IF statement
  ; -- evaluate condition
  %t9 = load i32, ptr %existing_s12356
  %t10 = add i32 0, 0
  %t11 = icmp ne i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L165, label %L166  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L165:
  ; [sparrow-templates-bindings.adb:81:10]
  ; CALL Forget
  ; apply Forget (procedure)
  %t15 = load i32, ptr %within_s12355
  %t16 = load {ptr, ptr}, ptr %name_s12354
  call void @sparrow__templates__bindings__forget_s3085687723(ptr %this_s12353, i32 %t15, {ptr, ptr} %t16)
  br label %L164
L166:
  br label %L164
  ; -- END IF
L164:
  ; [sparrow-templates-bindings.adb:83:7]
  ; ASSIGN .Scope_Total :=
  %t18 = getelementptr i8, ptr %this_s12353, i64 24  ; field
  %t20 = getelementptr i8, ptr %this_s12353, i64 24  ; field
  %t21 = load i32, ptr %t20  ; .Scope_Total
  %t22 = add i32 0, 1
  %t24 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t21, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L167, label %L168, !prof !0
L167:
  br label %L169
L169:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; arithmetic overflow
  unreachable
L168:
  %t30 = icmp sge i32 %t25, 0
  %t31 = icmp sle i32 %t25, 2147483647
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L171, label %L170, !prof !1
L170:
  br label %L169  ; bound check
L171:
  store i32 %t25, ptr %t18  ; assignment
  ; [sparrow-templates-bindings.adb:84:7]
  ; CALL Append
  ; apply Append (procedure)
  %t35 = getelementptr i8, ptr %t34, i64 0  ; field
  %t36 = load i32, ptr %within_s12355
  store i32 %t36, ptr %t35
  %t37 = getelementptr i8, ptr %t34, i64 4  ; field
  ; apply Str (type conversion)
  %t38 = load {ptr, ptr}, ptr %name_s12354
  %a.bounds = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t46 = icmp sle i32 %a1.first, %a1.last
  %t47 = icmp slt i32 %a1.first, 1
  %t48 = icmp sgt i32 %a1.first, 2147483647
  %t49 = or i1 %t47, %t48  ; low bound outside index subtype
  %t50 = icmp slt i32 %a1.last, 1
  %t51 = icmp sgt i32 %a1.last, 2147483647
  %t52 = or i1 %t50, %t51  ; high bound outside index subtype
  %t53 = or i1 %t49, %t52
  %t54 = and i1 %t46, %t53  ; non-null dim bound outside index subtype
  br i1 %t54, label %L172, label %L173, !prof !0
L172:
  br label %L169  ; array bound outside target index subtype
L173:
  %a.bounds.55 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.57 = load i32, ptr %a1.first.addr.56
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.59 = load i32, ptr %a1.last.addr.58
  %t60 = icmp sgt i32 %a1.first.57, %a1.last.59
  br i1 %t60, label %L174, label %L175
L175:
  %t63 = icmp sge i32 %a1.first.57, 1
  %t64 = icmp sle i32 %a1.first.57, 2147483647
  %t65 = and i1 %t63, %t64
  br i1 %t65, label %L177, label %L176, !prof !1
L176:
  br label %L169  ; bound check
L177:
  %t68 = icmp sge i32 %a1.last.59, 1
  %t69 = icmp sle i32 %a1.last.59, 2147483647
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L179, label %L178, !prof !1
L178:
  br label %L169  ; bound check
L179:
  br label %L174
L174:
  %t71 = sext i32 %a1.first.57 to i64
  %t72 = sext i32 %a1.last.59 to i64
  %t73 = sub i64 %t72, %t71
  %t74 = add i64 %t73, 1
  %t75 = icmp sgt i64 %t71, %t72
  %t76 = select i1 %t75, i64 0, i64 %t74
  %a.data = extractvalue {ptr, ptr} %t38, 0
  %t78 = add i64 %t76, 8  ; the bounds lead the elements
  %t79 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t78)  ; collection pool
  %t80 = getelementptr i8, ptr %t79, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t80, ptr %a.data, i64 %t76, i1 false)
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %t79, i32 0
  store i32 %a1.first.57, ptr %a1.first.addr.81
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %t79, i32 1
  store i32 %a1.last.59, ptr %a1.last.addr.82
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t80, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t79, 1
  store {ptr, ptr} %fat, ptr %t37
  %t85 = getelementptr i8, ptr %t34, i64 20  ; field
  store i8 2, ptr %t85
  %t87 = getelementptr i8, ptr %t34, i64 38  ; field
  %t89 = getelementptr i8, ptr %this_s12353, i64 24  ; field
  %t90 = load i32, ptr %t89  ; .Scope_Total
  store i32 %t90, ptr %t87
  %t91 = getelementptr i8, ptr %t34, i64 21  ; Text
  store {ptr, ptr} zeroinitializer, ptr %t91  ; access default = null
  %t92 = getelementptr i8, ptr %t34, i64 37  ; field
  store i8 0, ptr %t92
  call void @sparrow__templates__bindings__append_s3516572462(ptr %this_s12353, ptr %t34)
  ; [sparrow-templates-bindings.adb:86:7]
  ; RETURN from Add_Item
  %t95 = getelementptr i8, ptr %this_s12353, i64 24  ; field
  %t96 = load i32, ptr %t95  ; .Scope_Total
  ret i32 %t96
}


; ============================================================
; PROCEDURE Set_Empty_List
  ; [sparrow-templates-bindings.adb:89:4]
; ============================================================
define void @sparrow__templates__bindings__set_empty_list_s4090442109(ptr nonnull noalias dereferenceable(28) %p0, {ptr, ptr} %p1, i32 %p2) {
entry:
  %name_s12358 = alloca {ptr, ptr}
  %within_s12359 = alloca i32
  %t9 = alloca [42 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L181, label %L180, !prof !1  ; stack extent probe
L180:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L181
L181:
  %this_s12357 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12358
  store i32 %p2, ptr %within_s12359
  ; [sparrow-templates-bindings.adb:90:7]
  ; CALL Forget
  ; apply Forget (procedure)
  %t6 = load i32, ptr %within_s12359
  %t7 = load {ptr, ptr}, ptr %name_s12358
  call void @sparrow__templates__bindings__forget_s3085687723(ptr %this_s12357, i32 %t6, {ptr, ptr} %t7)
  ; [sparrow-templates-bindings.adb:91:7]
  ; CALL Append
  ; apply Append (procedure)
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t11 = load i32, ptr %within_s12359
  store i32 %t11, ptr %t10
  %t12 = getelementptr i8, ptr %t9, i64 4  ; field
  ; apply Str (type conversion)
  %t13 = load {ptr, ptr}, ptr %name_s12358
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = icmp sle i32 %a1.first, %a1.last
  %t22 = icmp slt i32 %a1.first, 1
  %t23 = icmp sgt i32 %a1.first, 2147483647
  %t24 = or i1 %t22, %t23  ; low bound outside index subtype
  %t25 = icmp slt i32 %a1.last, 1
  %t26 = icmp sgt i32 %a1.last, 2147483647
  %t27 = or i1 %t25, %t26  ; high bound outside index subtype
  %t28 = or i1 %t24, %t27
  %t29 = and i1 %t21, %t28  ; non-null dim bound outside index subtype
  br i1 %t29, label %L182, label %L183, !prof !0
L182:
  br label %L184
L184:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; array bound outside target index subtype
  unreachable
L183:
  %a.bounds.31 = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %t36 = icmp sgt i32 %a1.first.33, %a1.last.35
  br i1 %t36, label %L185, label %L186
L186:
  %t39 = icmp sge i32 %a1.first.33, 1
  %t40 = icmp sle i32 %a1.first.33, 2147483647
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L188, label %L187, !prof !1
L187:
  br label %L184  ; bound check
L188:
  %t44 = icmp sge i32 %a1.last.35, 1
  %t45 = icmp sle i32 %a1.last.35, 2147483647
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L190, label %L189, !prof !1
L189:
  br label %L184  ; bound check
L190:
  br label %L185
L185:
  %t47 = sext i32 %a1.first.33 to i64
  %t48 = sext i32 %a1.last.35 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %a.data = extractvalue {ptr, ptr} %t13, 0
  %t54 = add i64 %t52, 8  ; the bounds lead the elements
  %t55 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t54)  ; collection pool
  %t56 = getelementptr i8, ptr %t55, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %a.data, i64 %t52, i1 false)
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %t55, i32 0
  store i32 %a1.first.33, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %t55, i32 1
  store i32 %a1.last.35, ptr %a1.last.addr.58
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t55, 1
  store {ptr, ptr} %fat, ptr %t12
  %t61 = getelementptr i8, ptr %t9, i64 20  ; field
  store i8 4, ptr %t61
  %t63 = getelementptr i8, ptr %t9, i64 21  ; Text
  store {ptr, ptr} zeroinitializer, ptr %t63  ; access default = null
  %t64 = getelementptr i8, ptr %t9, i64 37  ; field
  store i8 0, ptr %t64
  %t66 = getelementptr i8, ptr %t9, i64 38  ; field
  store i32 0, ptr %t66
  call void @sparrow__templates__bindings__append_s3516572462(ptr %this_s12357, ptr %t9)
  ret void
}


; ============================================================
; FUNCTION Add_Object
  ; [sparrow-templates-bindings.adb:95:4]
; ============================================================
define i32 @sparrow__templates__bindings__add_object_s2652999963(ptr nonnull noalias dereferenceable(28) %p0, {ptr, ptr} %p1, i32 %p2) {
entry:
  %name_s12361 = alloca {ptr, ptr}
  %within_s12362 = alloca i32
  %t25 = alloca [42 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L192, label %L191, !prof !1  ; stack extent probe
L191:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L192
L192:
  %this_s12360 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12361
  store i32 %p2, ptr %within_s12362
  ; [sparrow-templates-bindings.adb:97:7]
  ; CALL Forget
  ; apply Forget (procedure)
  %t6 = load i32, ptr %within_s12362
  %t7 = load {ptr, ptr}, ptr %name_s12361
  call void @sparrow__templates__bindings__forget_s3085687723(ptr %this_s12360, i32 %t6, {ptr, ptr} %t7)
  ; [sparrow-templates-bindings.adb:98:7]
  ; ASSIGN .Scope_Total :=
  %t9 = getelementptr i8, ptr %this_s12360, i64 24  ; field
  %t11 = getelementptr i8, ptr %this_s12360, i64 24  ; field
  %t12 = load i32, ptr %t11  ; .Scope_Total
  %t13 = add i32 0, 1
  %t15 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t12, i32 %t13)
  %t16 = extractvalue {i32, i1} %t15, 0
  %t17 = extractvalue {i32, i1} %t15, 1
  br i1 %t17, label %L193, label %L194, !prof !0
L193:
  br label %L195
L195:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; arithmetic overflow
  unreachable
L194:
  %t21 = icmp sge i32 %t16, 0
  %t22 = icmp sle i32 %t16, 2147483647
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L197, label %L196, !prof !1
L196:
  br label %L195  ; bound check
L197:
  store i32 %t16, ptr %t9  ; assignment
  ; [sparrow-templates-bindings.adb:99:7]
  ; CALL Append
  ; apply Append (procedure)
  %t26 = getelementptr i8, ptr %t25, i64 0  ; field
  %t27 = load i32, ptr %within_s12362
  store i32 %t27, ptr %t26
  %t28 = getelementptr i8, ptr %t25, i64 4  ; field
  ; apply Str (type conversion)
  %t29 = load {ptr, ptr}, ptr %name_s12361
  %a.bounds = extractvalue {ptr, ptr} %t29, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t37 = icmp sle i32 %a1.first, %a1.last
  %t38 = icmp slt i32 %a1.first, 1
  %t39 = icmp sgt i32 %a1.first, 2147483647
  %t40 = or i1 %t38, %t39  ; low bound outside index subtype
  %t41 = icmp slt i32 %a1.last, 1
  %t42 = icmp sgt i32 %a1.last, 2147483647
  %t43 = or i1 %t41, %t42  ; high bound outside index subtype
  %t44 = or i1 %t40, %t43
  %t45 = and i1 %t37, %t44  ; non-null dim bound outside index subtype
  br i1 %t45, label %L198, label %L199, !prof !0
L198:
  br label %L195  ; array bound outside target index subtype
L199:
  %a.bounds.46 = extractvalue {ptr, ptr} %t29, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %t51 = icmp sgt i32 %a1.first.48, %a1.last.50
  br i1 %t51, label %L200, label %L201
L201:
  %t54 = icmp sge i32 %a1.first.48, 1
  %t55 = icmp sle i32 %a1.first.48, 2147483647
  %t56 = and i1 %t54, %t55
  br i1 %t56, label %L203, label %L202, !prof !1
L202:
  br label %L195  ; bound check
L203:
  %t59 = icmp sge i32 %a1.last.50, 1
  %t60 = icmp sle i32 %a1.last.50, 2147483647
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L205, label %L204, !prof !1
L204:
  br label %L195  ; bound check
L205:
  br label %L200
L200:
  %t62 = sext i32 %a1.first.48 to i64
  %t63 = sext i32 %a1.last.50 to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %a.data = extractvalue {ptr, ptr} %t29, 0
  %t69 = add i64 %t67, 8  ; the bounds lead the elements
  %t70 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t69)  ; collection pool
  %t71 = getelementptr i8, ptr %t70, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t71, ptr %a.data, i64 %t67, i1 false)
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %t70, i32 0
  store i32 %a1.first.48, ptr %a1.first.addr.72
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %t70, i32 1
  store i32 %a1.last.50, ptr %a1.last.addr.73
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t71, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t70, 1
  store {ptr, ptr} %fat, ptr %t28
  %t76 = getelementptr i8, ptr %t25, i64 20  ; field
  store i8 3, ptr %t76
  %t78 = getelementptr i8, ptr %t25, i64 38  ; field
  %t80 = getelementptr i8, ptr %this_s12360, i64 24  ; field
  %t81 = load i32, ptr %t80  ; .Scope_Total
  store i32 %t81, ptr %t78
  %t82 = getelementptr i8, ptr %t25, i64 21  ; Text
  store {ptr, ptr} zeroinitializer, ptr %t82  ; access default = null
  %t83 = getelementptr i8, ptr %t25, i64 37  ; field
  store i8 0, ptr %t83
  call void @sparrow__templates__bindings__append_s3516572462(ptr %this_s12360, ptr %t25)
  ; [sparrow-templates-bindings.adb:101:7]
  ; RETURN from Add_Object
  %t86 = getelementptr i8, ptr %this_s12360, i64 24  ; field
  %t87 = load i32, ptr %t86  ; .Scope_Total
  ret i32 %t87
}


; ============================================================
; PROCEDURE Clear
  ; [sparrow-templates-bindings.adb:104:4]
; ============================================================
define void @sparrow__templates__bindings__clear_s2613483327(ptr nonnull noalias dereferenceable(28) %p0) {
entry:
  %index_s12364 = alloca i32  ; loop parameter
  %t38 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t66 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L207, label %L206, !prof !1  ; stack extent probe
L206:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L207
L207:
  %this_s12363 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-templates-bindings.adb:105:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t5 = add i32 0, 1
  %t7 = getelementptr i8, ptr %this_s12363, i64 20  ; field
  %t8 = load i32, ptr %t7  ; .Total
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t5, %t8
  br i1 %Index.range.null, label %L211, label %L208, !prof !5  ; -> loop.exit / loop.init
L208:
  store i32 %t5, ptr %index_s12364
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L209
L209:
  %t11 = load i32, ptr %index_s12364
  ; [sparrow-templates-bindings.adb:106:10]
  ; CALL Free
  ; apply Free (procedure)
  %t13 = getelementptr i8, ptr %this_s12363, i64 4  ; field
  %t14 = load {ptr, ptr}, ptr %t13  ; .Items
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = icmp eq ptr %a.data, null
  br i1 %t21, label %L212, label %L213, !prof !0
L212:
  br label %L214
L214:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; access check (null dereference)
  unreachable
L213:
  %t23 = load i32, ptr %index_s12364
  %a.last = sext i32 %t23 to i64
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t25  ; index - first
  %t28 = sub i64 %t26, %t25
  %t29 = add i64 %t28, 1
  %t30 = icmp slt i64 %t29, 1
  %index.room = select i1 %t30, i64 0, i64 %t29  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L215, label %L216, !prof !0
L215:
  br label %L214  ; index check failed
L216:
  %t33 = sext i32 %t23 to i64
  %t34 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t33, %t34  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [42 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t37 = getelementptr i8, ptr %a.elt.addr, i64 4  ; field
  %t39 = load {ptr, ptr}, ptr %t37
  store {ptr, ptr} %t39, ptr %t38  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t38)
  %t40 = load {ptr, ptr}, ptr %t38  ; copy-out
  store {ptr, ptr} %t40, ptr %t37  ; OUT param copy-back
  ; [sparrow-templates-bindings.adb:107:10]
  ; CALL Free
  ; apply Free (procedure)
  %t42 = getelementptr i8, ptr %this_s12363, i64 4  ; field
  %t43 = load {ptr, ptr}, ptr %t42  ; .Items
  %a.data.44 = extractvalue {ptr, ptr} %t43, 0
  %a.bounds.45 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = icmp eq ptr %a.data.44, null
  br i1 %t50, label %L217, label %L218, !prof !0
L217:
  br label %L214  ; access check (null dereference)
L218:
  %t51 = load i32, ptr %index_s12364
  %a.last.52 = sext i32 %t51 to i64
  %t53 = sext i32 %a1.first.47 to i64
  %t54 = sext i32 %a1.last.49 to i64
  %index.offset.55 = sub i64 %a.last.52, %t53  ; index - first
  %t56 = sub i64 %t54, %t53
  %t57 = add i64 %t56, 1
  %t58 = icmp slt i64 %t57, 1
  %index.room.59 = select i1 %t58, i64 0, i64 %t57  ; the elements
  %index.outside.60 = icmp uge i64 %index.offset.55, %index.room.59
  br i1 %index.outside.60, label %L219, label %L220, !prof !0
L219:
  br label %L214  ; index check failed
L220:
  %t61 = sext i32 %t51 to i64
  %t62 = sext i32 %a1.first.47 to i64
  %elt.offset.63 = sub nsw i64 %t61, %t62  ; index - A'FIRST
  %a.elt.addr.64 = getelementptr inbounds [42 x i8], ptr %a.data.44, i64 %elt.offset.63  ; &A (I) (composite component)
  %t65 = getelementptr i8, ptr %a.elt.addr.64, i64 21  ; field
  %t67 = load {ptr, ptr}, ptr %t65
  store {ptr, ptr} %t67, ptr %t66  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t66)
  %t68 = load {ptr, ptr}, ptr %t66  ; copy-out
  store {ptr, ptr} %t68, ptr %t65  ; OUT param copy-back
  br label %L210
L210:
  %Index.at.last = icmp eq i32 %t11, %t8
  br i1 %Index.at.last, label %L211, label %L221  ; -> loop.exit / loop.inc
L221:
  %t70 = add nsw i32 %t11, 1
  store i32 %t70, ptr %index_s12364
  br label %L209
L211:
  ; [sparrow-templates-bindings.adb:109:7]
  ; ASSIGN .Total :=
  %t72 = getelementptr i8, ptr %this_s12363, i64 20  ; field
  %t73 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t73, ptr %t72  ; assignment
  ; [sparrow-templates-bindings.adb:110:7]
  ; ASSIGN .Scope_Total :=
  %t75 = getelementptr i8, ptr %this_s12363, i64 24  ; field
  ; bound check omitted: the operands confine the value to Scope
  store i32 0, ptr %t75  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-templates-bindings.adb:113:4]
; ============================================================
define void @sparrow__templates__bindings__free_s2613483327(ptr nonnull noalias dereferenceable(28) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L223, label %L222, !prof !1  ; stack extent probe
L222:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L223
L223:
  %this_s12365 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-templates-bindings.adb:114:7]
  ; CALL Clear
  ; apply Clear (procedure)
  call void @sparrow__templates__bindings__clear_s2613483327(ptr %this_s12365)
  ; [sparrow-templates-bindings.adb:115:7]
  ; CALL Free
  ; apply Free (procedure)
  %t7 = getelementptr i8, ptr %this_s12365, i64 4  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %t7
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t10 = icmp eq ptr %a.data, null
  br i1 %t10, label %L224, label %L225
L225:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = sext i32 %a1.first to i64
  %t17 = sext i32 %a1.last to i64
  %t18 = sub i64 %t17, %t16
  %t19 = add i64 %t18, 1
  %t20 = icmp sgt i64 %t16, %t17
  %t21 = select i1 %t20, i64 0, i64 %t19
  %t22 = icmp slt i64 %t21, 0
  %t23 = select i1 %t22, i64 0, i64 %t21
  %t24 = mul i64 %t23, 42  ; * element size
  %t25 = add i64 %t24, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__templates__bindings__binding_list_access, ptr %a.bounds, i64 %t25)
  br label %L224
L224:
  store {ptr, ptr} zeroinitializer, ptr %t7
  ret void
}


; ============================================================
; FUNCTION Kind_Of
  ; [sparrow-templates-bindings.adb:118:4]
; ============================================================
define i8 @sparrow__templates__bindings__kind_of_s3826310359(ptr nonnull readonly nocapture dereferenceable(28) %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %within_s12368 = alloca i32
  %name_s12369 = alloca {ptr, ptr}
  %t37 = alloca i1  ; whether the elements agree
  %index_s12370 = alloca i32  ; loop parameter
  %item__renamed_addr_s12371 = alloca ptr  ; renamed address slot
  %this_s12367 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12368
  store {ptr, ptr} %p2, ptr %name_s12369
  ; [sparrow-templates-bindings.adb:120:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load {ptr, ptr}, ptr %name_s12369
  %t6 = getelementptr [1 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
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
  %a.bounds.20 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.21 = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first.22 = load i32, ptr %a1.first.addr.21
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %t25 = sext i32 %a1.first.22 to i64
  %t26 = sext i32 %a1.last.24 to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t31 = icmp eq i64 %t19, %t30
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.data.33 = extractvalue {ptr, ptr} %fat, 0
  %t34 = icmp eq i64 %t19, 0
  %t35 = icmp eq i64 %t30, 0
  %t36 = and i1 %t34, %t35
  store i1 %t31, ptr %t37
  br i1 %t31, label %L229, label %L230
L229:
  %t38 = call i32 @memcmp (ptr %a.data, ptr %a.data.33, i64 %t19)
  %t39 = icmp eq i32 %t38, 0
  store i1 %t39, ptr %t37
  br label %L230
L230:
  %t40 = load i1, ptr %t37
  %t41 = or i1 %t36, %t40
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L231, label %L232  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L231:
  ; [sparrow-templates-bindings.adb:121:10]
  ; RETURN from Kind_Of
  ; bound check omitted: the operands confine the value to Value_Kind
  ret i8 5
L232:
  br label %L228
  ; -- END IF
L228:
  ; [sparrow-templates-bindings.adb:123:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t45 = add i32 0, 1
  %t47 = getelementptr i8, ptr %this_s12367, i64 20  ; field
  %t48 = load i32, ptr %t47  ; .Total
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t45, %t48
  br i1 %Index.range.null, label %L236, label %L233, !prof !5  ; -> loop.exit / loop.init
L233:
  store i32 %t45, ptr %index_s12370
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L234
L234:
  %t51 = load i32, ptr %index_s12370
  ; [sparrow-templates-bindings.adb:124:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %t53 = getelementptr i8, ptr %this_s12367, i64 4  ; field
  %t54 = load {ptr, ptr}, ptr %t53  ; .Items
  %a.data.55 = extractvalue {ptr, ptr} %t54, 0
  %a.bounds.56 = extractvalue {ptr, ptr} %t54, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t61 = icmp eq ptr %a.data.55, null
  br i1 %t61, label %L237, label %L238, !prof !0
L237:
  br label %L239
L239:
  %t62 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t62)  ; access check (null dereference)
  unreachable
L238:
  %t63 = load i32, ptr %index_s12370
  %a.last = sext i32 %t63 to i64
  %t65 = sext i32 %a1.first.58 to i64
  %t66 = sext i32 %a1.last.60 to i64
  %index.offset = sub i64 %a.last, %t65  ; index - first
  %t68 = sub i64 %t66, %t65
  %t69 = add i64 %t68, 1
  %t70 = icmp slt i64 %t69, 1
  %index.room = select i1 %t70, i64 0, i64 %t69  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L240, label %L241, !prof !0
L240:
  br label %L239  ; index check failed
L241:
  %t73 = sext i32 %t63 to i64
  %t74 = sext i32 %a1.first.58 to i64
  %elt.offset = sub nsw i64 %t73, %t74  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [42 x i8], ptr %a.data.55, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12371
  ; [sparrow-templates-bindings.adb:127:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Named (function)
  %t77 = load ptr, ptr %item__renamed_addr_s12371  ; renamed address
  %t78 = load i32, ptr %within_s12368
  %t79 = load {ptr, ptr}, ptr %name_s12369
  %t80 = call i8 @sparrow__templates__bindings__named_s2343979423(ptr %t77, i32 %t78, {ptr, ptr} %t79)
  %t81 = icmp ne i8 %t80, 0
  br i1 %t81, label %L243, label %L244  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L243:
  ; [sparrow-templates-bindings.adb:128:16]
  ; RETURN from Kind_Of
  ; [sparrow-templates-bindings.adb:128:24]
  ; CASE expression
  ; -- evaluate selecting expression
  %t82 = load ptr, ptr %item__renamed_addr_s12371  ; renamed address
  %t83 = getelementptr i8, ptr %t82, i64 20  ; field
  %t84 = load i8, ptr %t83  ; .Kind
  ; -- dispatch 4 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %t84, label %L246 [ i8 0, label %L247 i8 1, label %L248 i8 2, label %L249 i8 4, label %L249 i8 3, label %L250 ]
  ; -- CASE expression alternatives
L247:
  br label %L251
L251:
  br label %L245
L248:
  ; [sparrow-templates-bindings.adb:130:70]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t86 = load ptr, ptr %item__renamed_addr_s12371  ; renamed address
  %t87 = getelementptr i8, ptr %t86, i64 37  ; field
  %t88 = load i8, ptr %t87  ; .Flag
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L253, label %L254  ; IF expression condition
L253:
  br label %L255
L255:
  br label %L252
L254:
  br label %L256
L256:
  br label %L252
L252:
  %t92 = phi i8 [ 2, %L255 ], [ 1, %L256 ]
  br label %L257
L257:
  br label %L245
L249:
  br label %L258
L258:
  br label %L245
L250:
  br label %L259
L259:
  br label %L245
L246:
  br label %L239  ; case expression: no alternative covers the selecting expression
L245:
  %t95 = phi i8 [ 3, %L251 ], [ %t92, %L257 ], [ 4, %L258 ], [ 5, %L259 ]
  ret i8 %t95
L244:
  br label %L242
  ; -- END IF
L242:
  br label %L235
L235:
  %Index.at.last = icmp eq i32 %t51, %t48
  br i1 %Index.at.last, label %L236, label %L260  ; -> loop.exit / loop.inc
L260:
  %t97 = add nsw i32 %t51, 1
  store i32 %t97, ptr %index_s12370
  br label %L234
L236:
  ; [sparrow-templates-bindings.adb:136:7]
  ; RETURN from Kind_Of
  ; bound check omitted: the operands confine the value to Value_Kind
  ret i8 0
}


; ============================================================
; PROCEDURE Append_Value
  ; [sparrow-templates-bindings.adb:139:4]
; ============================================================
define void @sparrow__templates__bindings__append_value_s3897199167(ptr nonnull readonly nocapture dereferenceable(28) %p0, i32 %p1, {ptr, ptr} %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %within_s12375 = alloca i32
  %name_s12376 = alloca {ptr, ptr}
  %index_s12378 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L262, label %L261, !prof !1  ; stack extent probe
L261:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L262
L262:
  %this_s12374 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12375
  store {ptr, ptr} %p2, ptr %name_s12376
  %to_s12377 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-templates-bindings.adb:140:7]
  ; CONST Index : i32
  ; apply Find (function)
  %t6 = load i32, ptr %within_s12375
  %t7 = load {ptr, ptr}, ptr %name_s12376
  %t8 = call i32 @sparrow__templates__bindings__find_s2846097496(ptr %this_s12374, i32 %t6, {ptr, ptr} %t7)
  store i32 %t8, ptr %index_s12378
  ; [sparrow-templates-bindings.adb:142:7]
  ; IF statement
  ; -- evaluate condition
  %t9 = load i32, ptr %index_s12378
  %t10 = add i32 0, 0
  %t11 = icmp ne i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Landthen_check266
Landthen_check266:
  br i1 %t13, label %Landthen_right264, label %Landthen_done265
Landthen_right264:
  %t15 = getelementptr i8, ptr %this_s12374, i64 4  ; field
  %t16 = load {ptr, ptr}, ptr %t15  ; .Items
  %a.data = extractvalue {ptr, ptr} %t16, 0
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t23 = icmp eq ptr %a.data, null
  br i1 %t23, label %L267, label %L268, !prof !0
L267:
  br label %L269
L269:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; access check (null dereference)
  unreachable
L268:
  %t25 = load i32, ptr %index_s12378
  %a.last = sext i32 %t25 to i64
  %t27 = sext i32 %a1.first to i64
  %t28 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t27  ; index - first
  %t30 = sub i64 %t28, %t27
  %t31 = add i64 %t30, 1
  %t32 = icmp slt i64 %t31, 1
  %index.room = select i1 %t32, i64 0, i64 %t31  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L270, label %L271, !prof !0
L270:
  br label %L269  ; index check failed
L271:
  %t35 = sext i32 %t25 to i64
  %t36 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t35, %t36  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [42 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t39 = getelementptr i8, ptr %a.elt.addr, i64 20  ; field
  %t40 = load i8, ptr %t39  ; .Kind
  %t42 = icmp eq i8 %t40, 0
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br label %Landthen_merge272
Landthen_merge272:
  br label %Landthen_done265
Landthen_done265:
  %t45 = phi i1 [ false, %Landthen_check266 ], [ %t44, %Landthen_merge272 ]
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L273, label %L274  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L273:
  ; [sparrow-templates-bindings.adb:143:10]
  ; CALL Append
  ; apply Append (procedure)
  %t50 = getelementptr i8, ptr %this_s12374, i64 4  ; field
  %t51 = load {ptr, ptr}, ptr %t50  ; .Items
  %a.data.52 = extractvalue {ptr, ptr} %t51, 0
  %a.bounds.53 = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %t58 = icmp eq ptr %a.data.52, null
  br i1 %t58, label %L275, label %L276, !prof !0
L275:
  br label %L269  ; access check (null dereference)
L276:
  %t59 = load i32, ptr %index_s12378
  %a.last.60 = sext i32 %t59 to i64
  %t61 = sext i32 %a1.first.55 to i64
  %t62 = sext i32 %a1.last.57 to i64
  %index.offset.63 = sub i64 %a.last.60, %t61  ; index - first
  %t64 = sub i64 %t62, %t61
  %t65 = add i64 %t64, 1
  %t66 = icmp slt i64 %t65, 1
  %index.room.67 = select i1 %t66, i64 0, i64 %t65  ; the elements
  %index.outside.68 = icmp uge i64 %index.offset.63, %index.room.67
  br i1 %index.outside.68, label %L277, label %L278, !prof !0
L277:
  br label %L269  ; index check failed
L278:
  %t69 = sext i32 %t59 to i64
  %t70 = sext i32 %a1.first.55 to i64
  %elt.offset.71 = sub nsw i64 %t69, %t70  ; index - A'FIRST
  %a.elt.addr.72 = getelementptr inbounds [42 x i8], ptr %a.data.52, i64 %elt.offset.71  ; &A (I) (composite component)
  %t73 = getelementptr i8, ptr %a.elt.addr.72, i64 21  ; field
  %t74 = load {ptr, ptr}, ptr %t73  ; .Text
  %a.data.76 = extractvalue {ptr, ptr} %t74, 0
  %t77 = icmp eq ptr %a.data.76, null
  br i1 %t77, label %L279, label %L280, !prof !0
L279:
  br label %L269  ; access check (null dereference)
L280:
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12377, {ptr, ptr} %t74)
  br label %L263
L274:
  br label %L263
  ; -- END IF
L263:
  ret void
}


; ============================================================
; FUNCTION Item_Count
  ; [sparrow-templates-bindings.adb:147:4]
; ============================================================
define i32 @sparrow__templates__bindings__item_count_s2846097496(ptr nonnull readonly nocapture dereferenceable(28) %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %within_s12381 = alloca i32
  %name_s12382 = alloca {ptr, ptr}
  %count_s12383 = alloca i32
  %index_s12384 = alloca i32  ; loop parameter
  %this_s12380 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12381
  store {ptr, ptr} %p2, ptr %name_s12382
  ; [sparrow-templates-bindings.adb:148:7]
  ; VAR Count : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %count_s12383
  ; [sparrow-templates-bindings.adb:150:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t6 = add i32 0, 1
  %t8 = getelementptr i8, ptr %this_s12380, i64 20  ; field
  %t9 = load i32, ptr %t8  ; .Total
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t6, %t9
  br i1 %Index.range.null, label %L286, label %L283, !prof !5  ; -> loop.exit / loop.init
L283:
  store i32 %t6, ptr %index_s12384
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L284
L284:
  %t12 = load i32, ptr %index_s12384
  ; [sparrow-templates-bindings.adb:151:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Named (function)
  %t14 = getelementptr i8, ptr %this_s12380, i64 4  ; field
  %t15 = load {ptr, ptr}, ptr %t14  ; .Items
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = icmp eq ptr %a.data, null
  br i1 %t22, label %L288, label %L289, !prof !0
L288:
  br label %L290
L290:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; access check (null dereference)
  unreachable
L289:
  %t24 = load i32, ptr %index_s12384
  %a.last = sext i32 %t24 to i64
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t26  ; index - first
  %t29 = sub i64 %t27, %t26
  %t30 = add i64 %t29, 1
  %t31 = icmp slt i64 %t30, 1
  %index.room = select i1 %t31, i64 0, i64 %t30  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L291, label %L292, !prof !0
L291:
  br label %L290  ; index check failed
L292:
  %t34 = sext i32 %t24 to i64
  %t35 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t34, %t35  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [42 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t38 = load i32, ptr %within_s12381
  %t39 = load {ptr, ptr}, ptr %name_s12382
  %t40 = call i8 @sparrow__templates__bindings__named_s2343979423(ptr %a.elt.addr, i32 %t38, {ptr, ptr} %t39)
  %t41 = icmp ne i8 %t40, 0
  br i1 %t41, label %L293, label %L294  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L293:
  ; [sparrow-templates-bindings.adb:152:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t43 = getelementptr i8, ptr %this_s12380, i64 4  ; field
  %t44 = load {ptr, ptr}, ptr %t43  ; .Items
  %a.data.45 = extractvalue {ptr, ptr} %t44, 0
  %a.bounds.46 = extractvalue {ptr, ptr} %t44, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %t51 = icmp eq ptr %a.data.45, null
  br i1 %t51, label %L295, label %L296, !prof !0
L295:
  br label %L290  ; access check (null dereference)
L296:
  %t52 = load i32, ptr %index_s12384
  %a.last.53 = sext i32 %t52 to i64
  %t54 = sext i32 %a1.first.48 to i64
  %t55 = sext i32 %a1.last.50 to i64
  %index.offset.56 = sub i64 %a.last.53, %t54  ; index - first
  %t57 = sub i64 %t55, %t54
  %t58 = add i64 %t57, 1
  %t59 = icmp slt i64 %t58, 1
  %index.room.60 = select i1 %t59, i64 0, i64 %t58  ; the elements
  %index.outside.61 = icmp uge i64 %index.offset.56, %index.room.60
  br i1 %index.outside.61, label %L297, label %L298, !prof !0
L297:
  br label %L290  ; index check failed
L298:
  %t62 = sext i32 %t52 to i64
  %t63 = sext i32 %a1.first.48 to i64
  %elt.offset.64 = sub nsw i64 %t62, %t63  ; index - A'FIRST
  %a.elt.addr.65 = getelementptr inbounds [42 x i8], ptr %a.data.45, i64 %elt.offset.64  ; &A (I) (composite component)
  %t66 = getelementptr i8, ptr %a.elt.addr.65, i64 20  ; field
  %t67 = load i8, ptr %t66  ; .Kind
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t67, label %L302 [ i8 2, label %L300 i8 3, label %L301 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L300)
L300:
  ; [sparrow-templates-bindings.adb:153:39]
  ; ASSIGN Count :=
  %t68 = load i32, ptr %count_s12383
  %t69 = add i32 0, 1
  %t71 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t68, i32 %t69)
  %t72 = extractvalue {i32, i1} %t71, 0
  %t73 = extractvalue {i32, i1} %t71, 1
  br i1 %t73, label %L303, label %L304, !prof !0
L303:
  br label %L290  ; arithmetic overflow
L304:
  %t77 = icmp sge i32 %t72, 0
  %t78 = icmp sle i32 %t72, 2147483647
  %t79 = and i1 %t77, %t78
  br i1 %t79, label %L306, label %L305, !prof !1
L305:
  br label %L290  ; bound check
L306:
  store i32 %t72, ptr %count_s12383  ; assignment
  br label %L299
  ; -- alternative #2 body (L301)
L301:
  ; [sparrow-templates-bindings.adb:154:39]
  ; RETURN from Item_Count
  %t80 = add i32 0, 1
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t80
  ; -- alternative #3 body (L302)
L302:
  br label %L299
  ; -- END CASE (L299)
L299:
  br label %L287
L294:
  br label %L287
  ; -- END IF
L287:
  br label %L285
L285:
  %Index.at.last = icmp eq i32 %t12, %t9
  br i1 %Index.at.last, label %L286, label %L307  ; -> loop.exit / loop.inc
L307:
  %t82 = add nsw i32 %t12, 1
  store i32 %t82, ptr %index_s12384
  br label %L284
L286:
  ; [sparrow-templates-bindings.adb:159:7]
  ; RETURN from Item_Count
  %t83 = load i32, ptr %count_s12383
  ret i32 %t83
}


; ============================================================
; FUNCTION Item
  ; [sparrow-templates-bindings.adb:162:4]
; ============================================================
define i32 @sparrow__templates__bindings__item_s3104954056(ptr nonnull readonly nocapture dereferenceable(28) %p0, i32 %p1, {ptr, ptr} %p2, i32 %p3) {
entry:
  %within_s12387 = alloca i32
  %name_s12388 = alloca {ptr, ptr}
  %index_s12389 = alloca i32
  %seen_s12390 = alloca i32
  %position_s12391 = alloca i32  ; loop parameter
  %each__renamed_addr_s12392 = alloca ptr  ; renamed address slot
  %t46 = alloca i1  ; membership choices
  %this_s12386 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12387
  store {ptr, ptr} %p2, ptr %name_s12388
  store i32 %p3, ptr %index_s12389
  ; [sparrow-templates-bindings.adb:163:7]
  ; VAR Seen : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %seen_s12390
  ; [sparrow-templates-bindings.adb:165:7]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t6 = add i32 0, 1
  %t8 = getelementptr i8, ptr %this_s12386, i64 20  ; field
  %t9 = load i32, ptr %t8  ; .Total
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %t6, %t9
  br i1 %Position.range.null, label %L313, label %L310, !prof !5  ; -> loop.exit / loop.init
L310:
  store i32 %t6, ptr %position_s12391
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L311
L311:
  %t12 = load i32, ptr %position_s12391
  ; [sparrow-templates-bindings.adb:166:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %t14 = getelementptr i8, ptr %this_s12386, i64 4  ; field
  %t15 = load {ptr, ptr}, ptr %t14  ; .Items
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = icmp eq ptr %a.data, null
  br i1 %t22, label %L314, label %L315, !prof !0
L314:
  br label %L316
L316:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; access check (null dereference)
  unreachable
L315:
  %t24 = load i32, ptr %position_s12391
  %a.last = sext i32 %t24 to i64
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t26  ; index - first
  %t29 = sub i64 %t27, %t26
  %t30 = add i64 %t29, 1
  %t31 = icmp slt i64 %t30, 1
  %index.room = select i1 %t31, i64 0, i64 %t30  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L317, label %L318, !prof !0
L317:
  br label %L316  ; index check failed
L318:
  %t34 = sext i32 %t24 to i64
  %t35 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t34, %t35  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [42 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %each__renamed_addr_s12392
  ; [sparrow-templates-bindings.adb:169:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Named (function)
  %t38 = load ptr, ptr %each__renamed_addr_s12392  ; renamed address
  %t39 = load i32, ptr %within_s12387
  %t40 = load {ptr, ptr}, ptr %name_s12388
  %t41 = call i8 @sparrow__templates__bindings__named_s2343979423(ptr %t38, i32 %t39, {ptr, ptr} %t40)
  %t42 = icmp ne i8 %t41, 0
  br label %Landthen_check322
Landthen_check322:
  br i1 %t42, label %Landthen_right320, label %Landthen_done321
Landthen_right320:
  %t43 = load ptr, ptr %each__renamed_addr_s12392  ; renamed address
  %t44 = getelementptr i8, ptr %t43, i64 20  ; field
  %t45 = load i8, ptr %t44  ; .Kind
  store i1 true, ptr %t46
  %t48 = icmp eq i8 %t45, 2
  %t49 = xor i1 %t48, 1
  %t50 = load i1, ptr %t46
  %t51 = and i1 %t50, %t49
  store i1 %t51, ptr %t46
  %t52 = load i1, ptr %t46
  br i1 %t52, label %L324, label %L323  ; try the next choice while none has matched
L324:
  %t54 = icmp eq i8 %t45, 3
  %t55 = xor i1 %t54, 1
  %t56 = load i1, ptr %t46
  %t57 = and i1 %t56, %t55
  store i1 %t57, ptr %t46
  br label %L323
L323:
  %t58 = load i1, ptr %t46
  %t59 = xor i1 %t58, 1
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br label %Landthen_merge325
Landthen_merge325:
  br label %Landthen_done321
Landthen_done321:
  %t62 = phi i1 [ false, %Landthen_check322 ], [ %t61, %Landthen_merge325 ]
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br i1 %t64, label %L326, label %L327  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L326:
  ; [sparrow-templates-bindings.adb:170:16]
  ; ASSIGN Seen :=
  %t65 = load i32, ptr %seen_s12390
  %t66 = add i32 0, 1
  %t68 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t65, i32 %t66)
  %t69 = extractvalue {i32, i1} %t68, 0
  %t70 = extractvalue {i32, i1} %t68, 1
  br i1 %t70, label %L328, label %L329, !prof !0
L328:
  br label %L316  ; arithmetic overflow
L329:
  %t74 = icmp sge i32 %t69, 0
  %t75 = icmp sle i32 %t69, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L331, label %L330, !prof !1
L330:
  br label %L316  ; bound check
L331:
  store i32 %t69, ptr %seen_s12390  ; assignment
  ; [sparrow-templates-bindings.adb:171:16]
  ; IF statement
  ; -- evaluate condition
  %t77 = load i32, ptr %seen_s12390
  %t78 = load i32, ptr %index_s12389
  %t79 = icmp eq i32 %t77, %t78
  %t80 = zext i1 %t79 to i8
  %t81 = icmp ne i8 %t80, 0
  br i1 %t81, label %L333, label %L334  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L333:
  ; [sparrow-templates-bindings.adb:172:19]
  ; RETURN from Item
  %t82 = load ptr, ptr %each__renamed_addr_s12392  ; renamed address
  %t83 = getelementptr i8, ptr %t82, i64 38  ; field
  %t84 = load i32, ptr %t83  ; .Child
  ret i32 %t84
L334:
  br label %L332
  ; -- END IF
L332:
  br label %L319
L327:
  br label %L319
  ; -- END IF
L319:
  br label %L312
L312:
  %Position.at.last = icmp eq i32 %t12, %t9
  br i1 %Position.at.last, label %L313, label %L335  ; -> loop.exit / loop.inc
L335:
  %t86 = add nsw i32 %t12, 1
  store i32 %t86, ptr %position_s12391
  br label %L311
L313:
  ; [sparrow-templates-bindings.adb:177:7]
  ; RETURN from Item
  %t87 = load i32, ptr %within_s12387
  ret i32 %t87
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-templates-bindings.adb:180:4]
; ============================================================
define void @sparrow__templates__bindings__finalize_s2613483327(ptr nonnull noalias dereferenceable(28) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L337, label %L336, !prof !1  ; stack extent probe
L336:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L337
L337:
  %this_s12394 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-templates-bindings.adb:181:7]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__templates__bindings__free_s2613483327(ptr %this_s12394)
  ret void
}

  ; [sparrow-templates-bindings.adb:205:4]
  ; VAR Set_View__COLLECTION : ptr
@sparrow__templates__bindings__set_view__collection = global ptr null, align 8

; ============================================================
; FUNCTION Kind_In
  ; [sparrow-templates-bindings.adb:208:4]
; ============================================================
define i8 @sparrow__templates__bindings__kind_in_s3848465983(i64 %p0, i32 %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %context_s12409 = alloca i64
  %within_s12410 = alloca i32
  %name_s12411 = alloca {ptr, ptr}
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  store i64 %p0, ptr %context_s12409
  store i32 %p1, ptr %within_s12410
  store {ptr, ptr} %p2, ptr %name_s12411
  ; [sparrow-templates-bindings.adb:209:15]
  ; RETURN from Kind_In
  ; apply Kind_Of (function)
  ; apply To_View (function)
  %t5 = load i64, ptr %context_s12409
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L340, label %L341, !prof !0
L340:
  br label %L342
L342:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L341:
  %t11 = load i32, ptr %within_s12410
  %t12 = load {ptr, ptr}, ptr %name_s12411
  %t13 = call i8 @sparrow__templates__bindings__kind_of_s3826310359(ptr %t7, i32 %t11, {ptr, ptr} %t12)
  ; bound check omitted: the operands confine the value to Value_Kind
  ret i8 %t13
}


; ============================================================
; PROCEDURE Append_In
  ; [sparrow-templates-bindings.adb:210:4]
; ============================================================
define void @sparrow__templates__bindings__append_in_s3498265031(i64 %p0, i32 %p1, {ptr, ptr} %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %context_s12413 = alloca i64
  %within_s12414 = alloca i32
  %name_s12415 = alloca {ptr, ptr}
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L344, label %L343, !prof !1  ; stack extent probe
L343:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L344
L344:
  store i64 %p0, ptr %context_s12413
  store i32 %p1, ptr %within_s12414
  store {ptr, ptr} %p2, ptr %name_s12415
  %to_s12416 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-templates-bindings.adb:211:7]
  ; CALL Append_Value
  ; apply Append_Value (procedure)
  ; apply To_View (function)
  %t5 = load i64, ptr %context_s12413
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L345, label %L346, !prof !0
L345:
  br label %L347
L347:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L346:
  %t11 = load i32, ptr %within_s12414
  %t12 = load {ptr, ptr}, ptr %name_s12415
  call void @sparrow__templates__bindings__append_value_s3897199167(ptr %t7, i32 %t11, {ptr, ptr} %t12, ptr %to_s12416)
  ret void
}


; ============================================================
; FUNCTION Count_In
  ; [sparrow-templates-bindings.adb:213:4]
; ============================================================
define i32 @sparrow__templates__bindings__count_in_s3815780304(i64 %p0, i32 %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %context_s12418 = alloca i64
  %within_s12419 = alloca i32
  %name_s12420 = alloca {ptr, ptr}
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  store i64 %p0, ptr %context_s12418
  store i32 %p1, ptr %within_s12419
  store {ptr, ptr} %p2, ptr %name_s12420
  ; [sparrow-templates-bindings.adb:214:18]
  ; RETURN from Count_In
  ; apply Item_Count (function)
  ; apply To_View (function)
  %t5 = load i64, ptr %context_s12418
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L350, label %L351, !prof !0
L350:
  br label %L352
L352:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L351:
  %t11 = load i32, ptr %within_s12419
  %t12 = load {ptr, ptr}, ptr %name_s12420
  %t13 = call i32 @sparrow__templates__bindings__item_count_s2846097496(ptr %t7, i32 %t11, {ptr, ptr} %t12)
  ret i32 %t13
}


; ============================================================
; FUNCTION Item_In
  ; [sparrow-templates-bindings.adb:215:4]
; ============================================================
define i32 @sparrow__templates__bindings__item_in_s3112155332(i64 %p0, i32 %p1, {ptr, ptr} %p2, i32 %p3) inlinehint {
entry:
  %context_s12422 = alloca i64
  %within_s12423 = alloca i32
  %name_s12424 = alloca {ptr, ptr}
  %index_s12425 = alloca i32
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  store i64 %p0, ptr %context_s12422
  store i32 %p1, ptr %within_s12423
  store {ptr, ptr} %p2, ptr %name_s12424
  store i32 %p3, ptr %index_s12425
  ; [sparrow-templates-bindings.adb:216:12]
  ; RETURN from Item_In
  ; apply Item (function)
  ; apply To_View (function)
  %t5 = load i64, ptr %context_s12422
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L355, label %L356, !prof !0
L355:
  br label %L357
L357:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L356:
  %t11 = load i32, ptr %within_s12423
  %t12 = load {ptr, ptr}, ptr %name_s12424
  %t13 = load i32, ptr %index_s12425
  %t14 = call i32 @sparrow__templates__bindings__item_s3104954056(ptr %t7, i32 %t11, {ptr, ptr} %t12, i32 %t13)
  ret i32 %t14
}


; ============================================================
; FUNCTION Source
  ; [sparrow-templates-bindings.adb:218:4]
; ============================================================
define ptr @sparrow__templates__bindings__source_s2185807151(ptr nonnull readonly dereferenceable(28) %p0) inlinehint {
entry:
  %this_s12426 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-templates-bindings.adb:219:7]
  ; RETURN from Source
  %t5 = call ptr @__ada_sec_stack_alloc(i64 76)  ; the result, built where it is returned
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t7 = ptrtoint ptr %this_s12426 to i64  ; 'ADDRESS
  store i64 %t7, ptr %t6
  %t8 = getelementptr i8, ptr %t5, i64 8  ; field
  store i32 0, ptr %t8
  %t10 = getelementptr i8, ptr %t5, i64 12  ; field
  %t11 = getelementptr i8, ptr @sparrow__templates__bindings__kind_in_s3848465983.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  store {ptr, ptr} %fat, ptr %t10
  %t14 = getelementptr i8, ptr %t5, i64 28  ; field
  %t15 = getelementptr i8, ptr @sparrow__templates__bindings__append_in_s3498265031.link, i64 0  ; 'Access
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr null, 1
  store {ptr, ptr} %fat.17, ptr %t14
  %t18 = getelementptr i8, ptr %t5, i64 44  ; field
  %t19 = getelementptr i8, ptr @sparrow__templates__bindings__count_in_s3815780304.link, i64 0  ; 'Access
  %fat.data.20 = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat.21 = insertvalue {ptr, ptr} %fat.data.20, ptr null, 1
  store {ptr, ptr} %fat.21, ptr %t18
  %t22 = getelementptr i8, ptr %t5, i64 60  ; field
  %t23 = getelementptr i8, ptr @sparrow__templates__bindings__item_in_s3112155332.link, i64 0  ; 'Access
  %fat.data.24 = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat.25 = insertvalue {ptr, ptr} %fat.data.24, ptr null, 1
  store {ptr, ptr} %fat.25, ptr %t22
  ret ptr %t5
}


; Package body elaboration
define void @sparrow__templates__bindings___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__templates__bindings__set_s3370489537.elab  ; Set body elaborated
  store i1 true, ptr @sparrow__templates__bindings__set_s3132247916.elab  ; Set body elaborated
  store i1 true, ptr @sparrow__templates__bindings__set_s3984935922.elab  ; Set body elaborated
  store i1 true, ptr @sparrow__templates__bindings__add_item_s2652999963.elab  ; Add_Item body elaborated
  store i1 true, ptr @sparrow__templates__bindings__set_empty_list_s4090442109.elab  ; Set_Empty_List body elaborated
  store i1 true, ptr @sparrow__templates__bindings__add_object_s2652999963.elab  ; Add_Object body elaborated
  store i1 true, ptr @sparrow__templates__bindings__clear_s2613483327.elab  ; Clear body elaborated
  store i1 true, ptr @sparrow__templates__bindings__free_s2613483327.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__templates__bindings__finalize_s2613483327.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__templates__bindings__add_rows.elab  ; Add_Rows body elaborated
  ; controlled Set_View__COLLECTION
  store i1 true, ptr @sparrow__templates__bindings__source_s2185807151.elab  ; Source body elaborated
  store i1 true, ptr @sparrow__templates__bindings.elab  ; Bindings body elaborated
  ret void
}


define void @sparrow__templates__bindings___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  store i32 1, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L362
L364:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L363
L362:
  br label %L366
L366:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L367 [ i32 1, label %L368 ]
L368:
  store i32 0, ptr %t1
  br label %L369
L369:
  %t8 = call ptr @__ada_chain_detach (ptr @sparrow__templates__bindings__set_view__collection)
  %t9 = icmp ne ptr %t8, null
  br i1 %t9, label %L370, label %L371
L370:
  %t10 = getelementptr i8, ptr %t8, i64 16
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %t10)
          to label %L372 unwind label %L365
L372:
  br label %L369
L371:
  br label %L366
L365:
  %t11 = landingpad { ptr, i32 }
          cleanup
  br label %L364
L363:
  store i8 1, ptr @__finalize_failed
  br label %L366
L367:
  %t12 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L373, label %L374, !prof !0
L373:
  br label %L375
L375:
  %t14 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t14)  ; a Finalize propagated an exception
  unreachable
L374:
  ret void
}

; String constants
@sparrow__templates__bindings.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__set_s3370489537.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__set_s3132247916.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__set_s3984935922.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__add_item_s2652999963.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__set_empty_list_s4090442109.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__add_object_s2652999963.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__clear_s2613483327.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__free_s2613483327.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__add_rows.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__source_s2185807151.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__finalize_s2613483327.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__named_s2343979423.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__find_s2846097496.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__append_s3516572462.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__templates__bindings__binding_list_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__templates__bindings__binding_list_access
@sparrow__templates__bindings__forget_s3085687723.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__buffers__ptr_str = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__buffers__ptr_str
@sparrow__templates__bindings__kind_of_s3826310359.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__templates__bindings__append_value_s3897199167.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__item_count_s2846097496.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__item_s3104954056.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__kind_in_s3848465983.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__append_in_s3498265031.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__count_in_s3815780304.elab = linkonce_odr global i1 false
@sparrow__templates__bindings__item_in_s3112155332.elab = linkonce_odr global i1 false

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

  ; [sparrow.ads:54:3]
  ; CONST Version : {ptr, ptr}

; ============================================================
; FUNCTION Truncation
  ; [sparrow.adb:10:3]
; ============================================================
; FUNCTION Floor
  ; [sparrow.adb:24:3]
; ============================================================
; FUNCTION Ceiling
  ; [sparrow.adb:34:3]
; Package body elaboration
define linkonce_odr void @sparrow___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__truncation_s2973613743.elab  ; Truncation body elaborated
  store i1 true, ptr @sparrow__floor_s2973613743.elab  ; Floor body elaborated
  store i1 true, ptr @sparrow__ceiling_s2973613743.elab  ; Ceiling body elaborated
  store i1 true, ptr @sparrow.elab  ; Sparrow body elaborated
  ret void
}


; String constants
@sparrow.elab = linkonce_odr global i1 false
@sparrow__floor_s2973613743.elab = linkonce_odr global i1 false
@sparrow__ceiling_s2973613743.elab = linkonce_odr global i1 false
@sparrow__truncation_s2973613743.elab = linkonce_odr global i1 false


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
; FUNCTION Elements_Prohibited
  ; [turboada-runtime-legacy.ada:2564:5]
; Protected object: Serials
@ada__containers__balanced_trees__serials = linkonce_odr global [56 x i8] zeroinitializer, align 8  ; protected object
; Protected type: Object_Lock

; ============================================================
; FUNCTION New_Lock
  ; [turboada-runtime-legacy.ada:2595:5]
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
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4885:5]
; ============================================================
; PROCEDURE Check_Cursors
  ; [turboada-runtime-legacy.ada:4890:5]
; ============================================================
; PROCEDURE Check_Elements
  ; [turboada-runtime-legacy.ada:4891:5]
; Protected body: Serials

; ============================================================
; PROCEDURE Next
  ; [turboada-runtime-legacy.ada:4893:7]
; ============================================================
; FUNCTION Fresh_Serial
  ; [turboada-runtime-legacy.ada:4895:5]
; ============================================================
; PROCEDURE Admit
  ; [turboada-runtime-legacy.ada:4899:7]
; ============================================================
; PROCEDURE Release
  ; [turboada-runtime-legacy.ada:4900:7]
; ============================================================
; PROCEDURE Take
  ; [turboada-runtime-legacy.ada:4905:5]
; ============================================================
; PROCEDURE Drop
  ; [turboada-runtime-legacy.ada:4911:5]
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
  br i1 %stack.fits, label %L805, label %L804, !prof !1  ; stack extent probe
L804:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L805
L805:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L807, label %L806, !prof !1
L806:
  br label %L808
L808:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L807:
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
@ada__containers__balanced_trees__object_lock__admit_s3825267641.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__object_lock__release_s4196202084.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__guards.elab = linkonce_odr global i1 false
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
@sparrow__os__no_file = external global ptr
; ============================================================
; FUNCTION Kind_Of
  ; [sparrow-templates.ads:58:4]
; ============================================================
; FUNCTION Item_Count
  ; [sparrow-templates.ads:60:4]
; ============================================================
; FUNCTION Item
  ; [sparrow-templates.ads:62:4]

; ============================================================
; PROCEDURE Append_Value
  ; [sparrow-templates.adb:12:4]

; ============================================================
; PROCEDURE Add_Operation
  ; [sparrow-templates.adb:26:4]
; ============================================================
; FUNCTION Is_Blank
  ; [sparrow-templates.adb:43:4]
; ============================================================
; PROCEDURE Compile
  ; [sparrow-templates.adb:45:4]
; ============================================================
; PROCEDURE Add_Literal (nested)
  ; [sparrow-templates.adb:59:7]
; ============================================================
; PROCEDURE Refuse (nested)
  ; [sparrow-templates.adb:53:7]
; ============================================================
; FUNCTION Error_Position
  ; [sparrow-templates.adb:207:4]
; ============================================================
; PROCEDURE Free
  ; [sparrow-templates.adb:209:4]
; ============================================================
; PROCEDURE Append_Html_Escaped
  ; [sparrow-templates.adb:219:4]
; ============================================================
; FUNCTION Resolve
  ; [sparrow-templates.adb:255:4]
; ============================================================
; FUNCTION Name (nested)
  ; [sparrow-templates.adb:264:7]
; ============================================================
; FUNCTION Find
  ; [sparrow-templates.adb:319:4]
; ============================================================
; PROCEDURE Render_Range
  ; [sparrow-templates.adb:329:4]
; ============================================================
; PROCEDURE Render_Template
  ; [sparrow-templates.adb:422:4]
; ============================================================
; PROCEDURE Render
  ; [sparrow-templates.adb:436:4]
; ============================================================
; PROCEDURE Add
  ; [sparrow-templates.adb:445:4]
; ============================================================
; PROCEDURE Read_File
  ; [sparrow-templates.adb:481:4]
; ============================================================
; PROCEDURE Load_Directory
  ; [sparrow-templates.adb:498:4]
; ============================================================
; FUNCTION Contains
  ; [sparrow-templates.adb:549:4]
; ============================================================
; PROCEDURE Render
  ; [sparrow-templates.adb:551:4]
; ============================================================
; PROCEDURE Free
  ; [sparrow-templates.adb:567:4]
; Package body elaboration
define linkonce_odr void @sparrow__templates___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__templates__append_value_s3560443373.elab  ; Append_Value body elaborated
  store i1 true, ptr @sparrow__templates__compile_s3604467084.elab  ; Compile body elaborated
  store i1 true, ptr @sparrow__templates__error_position_s3188641714.elab  ; Error_Position body elaborated
  store i1 true, ptr @sparrow__templates__free_s3133166999.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__templates__append_html_escaped_s3049062459.elab  ; Append_Html_Escaped body elaborated
  store i1 true, ptr @sparrow__templates__render_template_s3253692187.elab  ; Render_Template body elaborated
  store i1 true, ptr @sparrow__templates__render_s3301559149.elab  ; Render body elaborated
  store i1 true, ptr @sparrow__templates__add_s4285930691.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__templates__load_directory_s3570350276.elab  ; Load_Directory body elaborated
  store i1 true, ptr @sparrow__templates__contains_s3867610991.elab  ; Contains body elaborated
  store i1 true, ptr @sparrow__templates__render_s4139482953.elab  ; Render body elaborated
  store i1 true, ptr @sparrow__templates__free_s2378329564.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__templates.elab  ; Templates body elaborated
  ret void
}


; String constants
@sparrow__templates.elab = linkonce_odr global i1 false
@sparrow__templates__append_value_s3560443373.elab = linkonce_odr global i1 false
@sparrow__templates__compile_s3604467084.elab = linkonce_odr global i1 false
@sparrow__templates__error_position_s3188641714.elab = linkonce_odr global i1 false
@sparrow__templates__render_s3301559149.elab = linkonce_odr global i1 false
@sparrow__templates__free_s3133166999.elab = linkonce_odr global i1 false
@sparrow__templates__add_s4285930691.elab = linkonce_odr global i1 false
@sparrow__templates__load_directory_s3570350276.elab = linkonce_odr global i1 false
@sparrow__templates__contains_s3867610991.elab = linkonce_odr global i1 false
@sparrow__templates__render_s4139482953.elab = linkonce_odr global i1 false
@sparrow__templates__free_s2378329564.elab = linkonce_odr global i1 false
@sparrow__templates__append_html_escaped_s3049062459.elab = linkonce_odr global i1 false
@sparrow__templates__render_template_s3253692187.elab = linkonce_odr global i1 false
define linkonce_odr void @sparrow__templates__bindings__binding_set.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L2115
L2117:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L2116
L2115:
  invoke void @sparrow__templates__bindings__finalize_s2613483327(ptr %t1)
          to label %L2119 unwind label %L2118
L2119:
  br label %L2120
L2118:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L2117
L2116:
  store i8 1, ptr @__finalize_failed
  br label %L2120
L2120:
  ret void
}

declare void @sparrow__buffers__free_s2370060905(ptr nonnull)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__strings__adjust_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
define linkonce_odr i8 @sparrow__templates__bindings__kind_in_s3848465983.link(ptr %__parent_frame, i64 %p0, i32 %p1, {ptr, ptr} %p2) {
  %__r = tail call i8 @sparrow__templates__bindings__kind_in_s3848465983(i64 %p0, i32 %p1, {ptr, ptr} %p2)
  ret i8 %__r
}
define linkonce_odr void @sparrow__templates__bindings__append_in_s3498265031.link(ptr %__parent_frame, i64 %p0, i32 %p1, {ptr, ptr} %p2, ptr nonnull noalias dereferenceable(21) %p3) {
  tail call void @sparrow__templates__bindings__append_in_s3498265031(i64 %p0, i32 %p1, {ptr, ptr} %p2, ptr nonnull noalias dereferenceable(21) %p3)
  ret void
}
define linkonce_odr i32 @sparrow__templates__bindings__count_in_s3815780304.link(ptr %__parent_frame, i64 %p0, i32 %p1, {ptr, ptr} %p2) {
  %__r = tail call i32 @sparrow__templates__bindings__count_in_s3815780304(i64 %p0, i32 %p1, {ptr, ptr} %p2)
  ret i32 %__r
}
define linkonce_odr i32 @sparrow__templates__bindings__item_in_s3112155332.link(ptr %__parent_frame, i64 %p0, i32 %p1, {ptr, ptr} %p2, i32 %p3) {
  %__r = tail call i32 @sparrow__templates__bindings__item_in_s3112155332(i64 %p0, i32 %p1, {ptr, ptr} %p2, i32 %p3)
  ret i32 %__r
}
!7 = !{i8 0, i8 3}
