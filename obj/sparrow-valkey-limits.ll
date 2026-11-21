; Ada83 Compiler Output
; A check's raise arm is the exceptional one (RM 11.1); a null loop
; range (RM 5.5), a polled select (RM 9.7.1) and a pending abort
; (RM 9.10) are merely lopsided. These are the only weights the front
; end claims to know.
!0 = !{!"branch_weights", i32 1, i32 2000}
!1 = !{!"branch_weights", i32 2000, i32 1}
!5 = !{!"branch_weights", i32 1, i32 10}
!6 = !{!"branch_weights", i32 10, i32 1}
declare void @exit (i32)
declare ptr @malloc (i64)
declare void @free (ptr)
declare i32 @printf (ptr, ...)
declare i32 @snprintf (ptr noalias nocapture writeonly, i64, ptr nocapture readonly, ...)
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
declare double @llvm.round.f64 (double)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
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
; ---- Storage: the general heap, the collection pools, the stack probe,
;      the secondary stack ----
; new returns fresh storage, so it aliases nothing the caller holds.
; This is the storage that belongs to no collection -- the bounds of a
; library-level unconstrained array, and the allocator of a pooled
; collection whose created subtype outgrew the block -- so the only
; exhaustion it can report is the operating system's refusal.  A
; collection's own reservation is @__ada_collection_spare, and a
; collection sized by RM 13.2 'STORAGE_SIZE is counted object by object
; by its own @__rt_sscap global.
define linkonce_odr noalias ptr @__ada_allocate(i64 %size) uwtable {
entry:
  %p = call ptr @malloc (i64 %size)
  %isnull = icmp eq ptr %p, null
  br i1 %isnull, label %exhausted, label %ok
ok:
  ret ptr %p
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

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
@.detail.message_null_occurrence = linkonce_odr constant [66 x i8] c"Exception_Message was given an occurrence that holds no exception\00", align 2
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

define linkonce_odr void @__ada_pend_message({ptr, ptr} %message) nounwind {
entry:
  %data = extractvalue {ptr, ptr} %message, 0
  %message_bptr = extractvalue {ptr, ptr} %message, 1
  %low_gep = getelementptr { i32, i32 }, ptr %message_bptr, i32 0, i32 0
  %low = load i32, ptr %low_gep
  %high_gep = getelementptr { i32, i32 }, ptr %message_bptr, i32 0, i32 1
  %high = load i32, ptr %high_gep
  %low64 = sext i32 %low to i64
  %high64 = sext i32 %high to i64
  %span = sub i64 %high64, %low64
  %length = add i64 %span, 1
  call void @__ada_pend_text(ptr %data, i64 %length)
  ret void
}

define linkonce_odr void @__ada_occurrence_capture(ptr %x) nounwind {
entry:
  %current = load ptr, ptr @__current_exception
  %identity = ptrtoint ptr %current to i64
  store i64 %identity, ptr %x, align 1
  %detail_at = getelementptr i8, ptr %x, i64 8
  %length_at = getelementptr i8, ptr %x, i64 16
  %text_at = getelementptr i8, ptr %x, i64 20
  %detail = load ptr, ptr @__reported_detail
  %owned = icmp eq ptr %detail, @__exception_message
  br i1 %owned, label %held, label %kept
kept:
  %detail_word = ptrtoint ptr %detail to i64
  store i64 %detail_word, ptr %detail_at, align 1
  store i32 0, ptr %length_at, align 1
  ret void
held:
  %length = call i64 @strlen(ptr %detail)
  call void @llvm.memcpy.p0.p0.i64(ptr %text_at, ptr %detail, i64 %length, i1 false)
  store i64 0, ptr %detail_at, align 1
  %length32 = trunc i64 %length to i32
  store i32 %length32, ptr %length_at, align 1
  ret void
}

define linkonce_odr ptr @__ada_occurrence_text(ptr %x, ptr %length_out) nounwind {
entry:
  %detail_at = getelementptr i8, ptr %x, i64 8
  %detail_word = load i64, ptr %detail_at, align 1
  %kept = icmp ne i64 %detail_word, 0
  br i1 %kept, label %shared, label %held
shared:
  %detail = inttoptr i64 %detail_word to ptr
  %detail_length = call i64 @strlen(ptr %detail)
  store i64 %detail_length, ptr %length_out
  ret ptr %detail
held:
  %length_at = getelementptr i8, ptr %x, i64 16
  %held_length32 = load i32, ptr %length_at, align 1
  %held_length = sext i32 %held_length32 to i64
  store i64 %held_length, ptr %length_out
  %text_at = getelementptr i8, ptr %x, i64 20
  ret ptr %text_at
}

define linkonce_odr {ptr, ptr} @__ada_exception_message(ptr %x) uwtable {
entry:
  %length_slot = alloca i64, align 8
  %id = load i64, ptr %x, align 1
  %null = icmp eq i64 %id, 0
  br i1 %null, label %refuse, label %live
refuse:
  store ptr @.detail.message_null_occurrence, ptr @__pending_detail
  %refused = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %refused)
  unreachable
live:
  %data = call ptr @__ada_occurrence_text(ptr %x, ptr %length_slot)
  %length = load i64, ptr %length_slot
  %length_bt = trunc i64 %length to i32
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %length_bt, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %data, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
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

; ---- a real type's 'IMAGE: a sign or a leading blank, then Aft digits after the point, and an exponent for floating point ----
@.img_fmt_point = linkonce_odr constant [6 x i8] c"% .*f\00"
@.img_fmt_exponent = linkonce_odr constant [6 x i8] c"% .*E\00"
define linkonce_odr {ptr, ptr} @__ada_real_image(double %val, i32 %aft, i1 %exponent) uwtable {
entry:
  %buf = call ptr @__ada_sec_stack_alloc(i64 400)
  %fmt = select i1 %exponent, ptr @.img_fmt_exponent, ptr @.img_fmt_point
  %len32 = call i32 (ptr, i64, ptr, ...) @snprintf (ptr %buf, i64 400, ptr %fmt, i32 %aft, double %val)
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %len32, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %buf, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
}

; Exception identity globals
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__valkey__connection_error = linkonce_odr constant [32 x i8] c"SPARROW.VALKEY.CONNECTION_ERROR\00"
@__exc.sparrow__valkey__command_error = linkonce_odr constant [29 x i8] c"SPARROW.VALKEY.COMMAND_ERROR\00"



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
declare ptr @sparrow__valkey__pools__new_pool_s3074614369(ptr nonnull readonly dereferenceable(109), i32)
declare void @sparrow__valkey__pools__with_connection_s2525652881(ptr, {ptr, ptr})
declare void @sparrow__valkey__pools__read_replies_s3557550934(ptr nonnull dereferenceable(538))
@sparrow__logs__no_fields = external global {ptr, ptr}
declare {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__logs__field_s3720745613({ptr, ptr}, i64)
declare {ptr, ptr} @sparrow__logs__field_s3738088511({ptr, ptr}, i8)
declare {ptr, ptr} @sparrow__logs__field_s4142691905({ptr, ptr}, i64)
declare void @sparrow__logs__log_s2918265702(i8, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__debug_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__info_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__warning_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__error_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__logs__enabled_s2965963150(i8)
declare void @sparrow__logs__start_s4179053747(ptr nonnull, i8, {ptr, ptr})
declare void @sparrow__logs__add_s4075418929(ptr nonnull, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__add_s3941665816(ptr nonnull, {ptr, ptr}, i64)
declare void @sparrow__logs__add_s3058316260(ptr nonnull, {ptr, ptr}, i64)
declare void @sparrow__logs__write_s2980442583(ptr nonnull)
declare {ptr, ptr} @sparrow__logs__format_line_s4274324660(i8, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__configure_s2561426150(i8, i8)
declare void @sparrow__logs__configure_output_s2632593752(i8, i64, i8)
declare void @sparrow__logs__flush_s3825267641()
declare void @sparrow__logs__set_sink_s3361721162({ptr, ptr})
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

  ; [sparrow-valkey-limits.adb:11:4]
  ; CONST Take_Script : {ptr, ptr}
@sparrow__valkey__limits__take_script = global {ptr, ptr} zeroinitializer, align 4
; Protected object: Warnings
@sparrow__valkey__limits__warnings = global [64 x i8] zeroinitializer, align 8  ; protected object

; Protected body: Warnings

; ============================================================
; PROCEDURE Due
  ; [sparrow-valkey-limits.adb:35:7]
; ============================================================
define void @sparrow__valkey__limits__warnings__due_s2552860776(ptr %__po, i64 %p0, ptr nonnull noalias nocapture dereferenceable(1) %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2) {
entry:
  %now_s12422 = alloca i64
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__valkey__limits__warnings__warned_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__valkey__limits__warnings__last_s0 = getelementptr i8, ptr %__po, i64 49  ; protected component
  %sparrow__valkey__limits__warnings__quiet_s0 = getelementptr i8, ptr %__po, i64 57  ; protected component
  store i64 %p0, ptr %now_s12422
  %log_s12423 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %skipped_s12424 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-valkey-limits.adb:37:10]
  ; ASSIGN Log :=
  %t6 = load i8, ptr %sparrow__valkey__limits__warnings__warned_s0
  %t8 = icmp ne i8 %t6, 0
  %t9 = xor i1 %t8, 1
  %t7 = zext i1 %t9 to i8
  %t10 = icmp ne i8 %t7, 0
  br label %Lorelse_check5
Lorelse_check5:
  br i1 %t10, label %Lorelse_done4, label %Lorelse_right3
Lorelse_right3:
  %t11 = load i64, ptr %now_s12422
  %t12 = load i64, ptr %sparrow__valkey__limits__warnings__last_s0
  %t14 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t11, i64 %t12)
  %t15 = extractvalue {i64, i1} %t14, 0
  %t16 = extractvalue {i64, i1} %t14, 1
  br i1 %t16, label %L6, label %L7, !prof !0
L6:
  br label %L8
L8:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; arithmetic overflow
  unreachable
L7:
  %t20 = fadd double 0.0, 0x3EE4F8B588E368F1  ; SMALL=1e-05
  %t21 = fdiv double 0x4024000000000000, %t20  ; value/ SMALL
  %t22 = call double @llvm.round.f64(double %t21)
  %t23 = fcmp oge double %t22, 0xC3E0000000000000
  %t24 = fcmp olt double %t22, 0x43E0000000000000
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L10, label %L9, !prof !1
L9:
  br label %L8  ; real value outside fixed representation
L10:
  %t26 = fptosi double %t22 to i64
  %t19 = icmp sge i64 %t15, %t26
  %t27 = zext i1 %t19 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Lorelse_merge11
Lorelse_merge11:
  br label %Lorelse_done4
Lorelse_done4:
  %t29 = phi i1 [ true, %Lorelse_check5 ], [ %t28, %Lorelse_merge11 ]
  %t30 = zext i1 %t29 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t30, ptr %log_s12423  ; assignment
  ; [sparrow-valkey-limits.adb:38:10]
  ; IF statement
  ; -- evaluate condition
  %t32 = load i8, ptr %log_s12423
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L13, label %L14  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L13:
  ; [sparrow-valkey-limits.adb:39:13]
  ; ASSIGN Warned :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %sparrow__valkey__limits__warnings__warned_s0  ; assignment
  ; [sparrow-valkey-limits.adb:40:13]
  ; ASSIGN Last :=
  %t36 = load i64, ptr %now_s12422
  %t38 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t39 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t40 = icmp sge i64 %t36, %t38
  %t41 = icmp sle i64 %t36, %t39
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L16, label %L15, !prof !1
L15:
  br label %L8  ; bound check
L16:
  store i64 %t36, ptr %sparrow__valkey__limits__warnings__last_s0  ; assignment
  ; [sparrow-valkey-limits.adb:41:13]
  ; ASSIGN Skipped :=
  %t43 = load i32, ptr %sparrow__valkey__limits__warnings__quiet_s0
  store i32 %t43, ptr %skipped_s12424  ; assignment
  ; [sparrow-valkey-limits.adb:42:13]
  ; ASSIGN Quiet :=
  %t45 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t45, ptr %sparrow__valkey__limits__warnings__quiet_s0  ; assignment
  br label %L12
L14:
  ; -- ELSE branch
  ; [sparrow-valkey-limits.adb:44:13]
  ; ASSIGN Skipped :=
  %t47 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t47, ptr %skipped_s12424  ; assignment
  ; [sparrow-valkey-limits.adb:45:13]
  ; ASSIGN Quiet :=
  %t49 = load i32, ptr %sparrow__valkey__limits__warnings__quiet_s0
  %t50 = add i32 0, 1
  %t52 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t49, i32 %t50)
  %t53 = extractvalue {i32, i1} %t52, 0
  %t54 = extractvalue {i32, i1} %t52, 1
  br i1 %t54, label %L17, label %L18, !prof !0
L17:
  br label %L8  ; arithmetic overflow
L18:
  %t58 = icmp sge i32 %t53, 0
  %t59 = icmp sle i32 %t53, 2147483647
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L20, label %L19, !prof !1
L19:
  br label %L8  ; bound check
L20:
  store i32 %t53, ptr %sparrow__valkey__limits__warnings__quiet_s0  ; assignment
  br label %L12
  ; -- END IF
L12:
  ret void
}

  ; [sparrow-valkey-limits.adb:54:4]
  ; VAR Ptr_Valkey_Buckets__COLLECTION : ptr
@sparrow__valkey__limits__ptr_valkey_buckets__collection = global ptr null, align 8

; ============================================================
; FUNCTION Buckets
  ; [sparrow-valkey-limits.adb:65:4]
; ============================================================
define ptr @sparrow__valkey__limits__buckets_s2368516084({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i32 %p3, {ptr, ptr} %p4) personality ptr @__ada_personality {
entry:
  %url_s12433 = alloca {ptr, ptr}
  %name_s12434 = alloca {ptr, ptr}
  %prefix_s12435 = alloca {ptr, ptr}
  %connections_s12436 = alloca i32
  %trust_file_s12437 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %state_s12438 = alloca ptr, align 8
  %t11 = alloca [32 x i8]  ; record aggregate
  %t17 = alloca ptr  ; anonymous object
  store ptr null, ptr %t17
  %t113 = alloca ptr  ; anonymous object
  store ptr null, ptr %t113
  %t114 = alloca ptr  ; anonymous object
  store ptr null, ptr %t114
  %t131 = alloca ptr
  %t141 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L22, label %L21, !prof !1  ; stack extent probe
L21:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L22
L22:
  store {ptr, ptr} %p0, ptr %url_s12433
  store {ptr, ptr} %p1, ptr %name_s12434
  store {ptr, ptr} %p2, ptr %prefix_s12435
  store i32 %p3, ptr %connections_s12436
  store {ptr, ptr} %p4, ptr %trust_file_s12437
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L23
L25:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L24
L23:
  ; [sparrow-valkey-limits.adb:72:7]
  ; CONST State : ptr
  %t12 = getelementptr i8, ptr %t11, i64 0  ; field
  ; apply New_Pool (function)
  ; apply Server_At (function)
  %t13 = load {ptr, ptr}, ptr %url_s12433
  %t14 = load {ptr, ptr}, ptr %trust_file_s12437
  %t15 = add i32 0, 5000
  %t16 = invoke ptr @sparrow__valkey__server_at_s2588335536({ptr, ptr} %t13, {ptr, ptr} %t14, i32 %t15)
          to label %L27 unwind label %L26
L27:
  store ptr %t16, ptr %t17
  store i32 1, ptr %t7
  %t18 = load i32, ptr %connections_s12436
  %t19 = invoke ptr @sparrow__valkey__pools__new_pool_s3074614369(ptr %t16, i32 %t18)
          to label %L28 unwind label %L26
L28:
  store ptr %t19, ptr %t12
  %t20 = getelementptr i8, ptr %t11, i64 8  ; field
  ; apply To_Str_Unbound (function)
  %t21 = load {ptr, ptr}, ptr %prefix_s12435
  %t22 = getelementptr [6 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t22, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t25 = load {ptr, ptr}, ptr %name_s12434
  %t26 = getelementptr [1 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.27 = insertvalue {ptr, ptr} undef, ptr %t26, 0
  %fat.28 = insertvalue {ptr, ptr} %fat.data.27, ptr @.bnd2, 1
  %a.bounds = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t21, 0
  %a.bounds.35 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 0
  %a1.first.37 = load i32, ptr %a1.first.addr.36
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.39 = load i32, ptr %a1.last.addr.38
  %a.data.40 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.41 = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %a.data.46 = extractvalue {ptr, ptr} %t25, 0
  %a.bounds.47 = extractvalue {ptr, ptr} %fat.28, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %a.data.52 = extractvalue {ptr, ptr} %fat.28, 0
  %t53 = sext i32 %a1.first to i64
  %t54 = sext i32 %a1.last to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t59 = sext i32 %a1.first.37 to i64
  %t60 = sext i32 %a1.last.39 to i64
  %t61 = sub i64 %t60, %t59
  %t62 = add i64 %t61, 1
  %t63 = icmp sgt i64 %t59, %t60
  %t64 = select i1 %t63, i64 0, i64 %t62
  %t65 = add i64 %t58, %t64
  %t66 = sext i32 %a1.first.43 to i64
  %t67 = sext i32 %a1.last.45 to i64
  %t68 = sub i64 %t67, %t66
  %t69 = add i64 %t68, 1
  %t70 = icmp sgt i64 %t66, %t67
  %t71 = select i1 %t70, i64 0, i64 %t69
  %t72 = add i64 %t65, %t71
  %t73 = sext i32 %a1.first.49 to i64
  %t74 = sext i32 %a1.last.51 to i64
  %t75 = sub i64 %t74, %t73
  %t76 = add i64 %t75, 1
  %t77 = icmp sgt i64 %t73, %t74
  %t78 = select i1 %t77, i64 0, i64 %t76
  %t79 = add i64 %t72, %t78
  %t80 = icmp eq i64 %t58, 0
  %t81 = select i1 %t80, i32 %a1.first.37, i32 %a1.first  ; result low (null-left → right's low)
  %t82 = icmp eq i64 %t65, 0
  %t83 = select i1 %t82, i32 %a1.first.43, i32 %t81  ; result low (null-left → right's low)
  %t84 = icmp eq i64 %t72, 0
  %t85 = select i1 %t84, i32 %a1.first.49, i32 %t83  ; result low (null-left → right's low)
  %t86 = sext i32 %t85 to i64
  %t87 = add i64 %t86, %t79
  %t88 = sub i64 %t87, 1  ; low + total_len - 1
  %t89 = sext i32 %a1.last.51 to i64
  %t90 = select i1 %t84, i64 %t89, i64 %t88  ; result high (null-left → right's high)
  %t91 = icmp ne i64 %t79, 0
  %t93 = sext i32 2147483647 to i64
  %t94 = icmp sgt i64 %t90, %t93
  %t95 = and i1 %t94, %t91  ; upper-bound check (non-null result)
  br i1 %t95, label %L29, label %L30, !prof !0
L29:
  %t96 = ptrtoint ptr @__exc.constraint_error to i64
  %t97 = inttoptr i64 %t96 to ptr
  store ptr %t97, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t98 = load ptr, ptr @__pending_detail
  store ptr %t98, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L25
L30:
  %a.block.bytes = add i64 %t79, 8  ; bounds and elements together
  %a.bounds.100 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L31 unwind label %L26
L31:
  %a.data.101 = getelementptr i8, ptr %a.bounds.100, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.101, ptr %a.data, i64 %t58, i1 false)
  %t102 = getelementptr i8, ptr %a.data.101, i64 %t58
  call void @llvm.memcpy.p0.p0.i64(ptr %t102, ptr %a.data.40, i64 %t64, i1 false)
  %t103 = add i64 %t58, %t64  ; past operand 2
  %t104 = getelementptr i8, ptr %a.data.101, i64 %t103
  call void @llvm.memcpy.p0.p0.i64(ptr %t104, ptr %a.data.46, i64 %t71, i1 false)
  %t105 = add i64 %t103, %t71  ; past operand 3
  %t106 = getelementptr i8, ptr %a.data.101, i64 %t105
  call void @llvm.memcpy.p0.p0.i64(ptr %t106, ptr %a.data.52, i64 %t78, i1 false)
  %t107 = trunc i64 %t90 to i32
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  store i32 %t85, ptr %a1.first.addr.108
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.100, i32 1
  store i32 %t107, ptr %a1.last.addr.109
  %fat.data.110 = insertvalue {ptr, ptr} undef, ptr %a.data.101, 0
  %fat.111 = insertvalue {ptr, ptr} %fat.data.110, ptr %a.bounds.100, 1
  %t112 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.111)
          to label %L32 unwind label %L26
L32:
  store ptr %t112, ptr %t113
  store i32 2, ptr %t7
  call void @llvm.memcpy.p0.p0.i64(ptr %t20, ptr %t112, i64 24, i1 false)
  store ptr null, ptr %t113
  store i32 1, ptr %t7
  store ptr %t11, ptr %t114
  store i32 2, ptr %t7
  %t115 = add i32 0, 0  ; static level
  %t116 = add i32 0, 0  ; static level
  %t117 = icmp sgt i32 %t115, %t116
  br i1 %t117, label %L33, label %L34, !prof !0
L33:
  %t118 = ptrtoint ptr @__exc.program_error to i64
  %t119 = inttoptr i64 %t118 to ptr
  store ptr %t119, ptr @__current_exception  ; accessibility check
  %t120 = load ptr, ptr @__pending_detail
  store ptr %t120, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L25
L34:
  %t122 = add i64 32, 16  ; collection node
  %t123 = invoke ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__valkey__limits__ptr_valkey_buckets, i64 %t122)  ; collection pool
          to label %L35 unwind label %L26
L35:
  call void @__ada_chain_link (ptr @sparrow__valkey__limits__ptr_valkey_buckets__collection, ptr %t123)
  %t125 = getelementptr i8, ptr %t123, i64 16
  call void @llvm.memmove.p0.p0.i64(ptr %t125, ptr %t11, i64 32, i1 false)
  store ptr null, ptr %t114
  store i32 1, ptr %t7
  store ptr %t125, ptr %state_s12438
  br label %L36
L26:
  %t127 = landingpad { ptr, i32 }
          cleanup
  br label %L25
L24:
  %t128 = call i64 @__ada_current_exception()
  %t129 = load ptr, ptr @__reported_detail
  %t130 = call ptr @__ada_master_current()
  store ptr %t130, ptr %t131
  br label %L37
L39:
  %t132 = load ptr, ptr %t131
  call void @__ada_master_unwind(ptr %t132)
  br label %L38
L37:
  br label %L41
L41:
  %t133 = load i32, ptr %t7
  switch i32 %t133, label %L42 [ i32 1, label %L43 ]
L43:
  store i32 0, ptr %t7
  %t134 = load ptr, ptr %t17
  %t135 = icmp ne ptr %t134, null
  br i1 %t135, label %L44, label %L41
L44:
  store ptr null, ptr %t17
  invoke void @sparrow__valkey__server.finalize(ptr %t134)
          to label %L45 unwind label %L40
L45:
  br label %L41
L40:
  %t136 = landingpad { ptr, i32 }
          cleanup
  br label %L39
L38:
  store i8 1, ptr @__finalize_failed
  br label %L41
L42:
  %t137 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t138 = icmp ne i8 %t137, 0
  br i1 %t138, label %L46, label %L47, !prof !0
L46:
  br label %L48
L48:
  %t139 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t139)  ; a Finalize propagated an exception
  unreachable
L47:
  store ptr %t129, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t128)  ; propagates after finalization
  unreachable
L36:
  %t140 = call ptr @__ada_master_current()
  store ptr %t140, ptr %t141
  br label %L49
L51:
  %t142 = load ptr, ptr %t141
  call void @__ada_master_unwind(ptr %t142)
  br label %L50
L49:
  br label %L53
L53:
  %t143 = load i32, ptr %t7
  switch i32 %t143, label %L54 [ i32 1, label %L55 ]
L55:
  store i32 0, ptr %t7
  %t144 = load ptr, ptr %t17
  %t145 = icmp ne ptr %t144, null
  br i1 %t145, label %L56, label %L53
L56:
  store ptr null, ptr %t17
  invoke void @sparrow__valkey__server.finalize(ptr %t144)
          to label %L57 unwind label %L52
L57:
  br label %L53
L52:
  %t146 = landingpad { ptr, i32 }
          cleanup
  br label %L51
L50:
  store i8 1, ptr @__finalize_failed
  br label %L53
L54:
  %t147 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t148 = icmp ne i8 %t147, 0
  br i1 %t148, label %L58, label %L59, !prof !0
L58:
  br label %L48  ; a Finalize propagated an exception
L59:
  ; [sparrow-valkey-limits.adb:76:7]
  ; RETURN from Buckets
  %t150 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__stores__bucket_store_access, i64 24)  ; collection pool
  %t151 = getelementptr i8, ptr %t150, i64 0  ; field
  %t153 = load ptr, ptr %state_s12438
  %t154 = icmp eq ptr %t153, null
  br i1 %t154, label %L60, label %L61, !prof !0
L60:
  br label %L62
L62:
  %t155 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t155)  ; access check (null dereference)
  unreachable
L61:
  %t152 = ptrtoint ptr %t153 to i64  ; 'ADDRESS (component)
  store i64 %t152, ptr %t151
  %t156 = getelementptr i8, ptr %t150, i64 8  ; field
  %t157 = getelementptr i8, ptr @sparrow__valkey__limits__take_s4026905166.link, i64 0  ; 'Access
  %fat.data.158 = insertvalue {ptr, ptr} undef, ptr %t157, 0
  %fat.159 = insertvalue {ptr, ptr} %fat.data.158, ptr null, 1
  store {ptr, ptr} %fat.159, ptr %t156
  %t160 = add i32 0, 0  ; static level
  %t161 = add i32 0, 0  ; static level
  %t162 = icmp sgt i32 %t160, %t161
  br i1 %t162, label %L63, label %L64, !prof !0
L63:
  br label %L48  ; accessibility check
L64:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret ptr %t150
}


; ============================================================
; PROCEDURE Take
  ; [sparrow-valkey-limits.adb:79:4]
; ============================================================
define void @sparrow__valkey__limits__take_s4026905166(i64 %p0, {ptr, ptr} %p1, double %p2, i32 %p3, ptr nonnull noalias nocapture dereferenceable(1) %p4, ptr nonnull noalias nocapture dereferenceable(4) %p5) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 96, align 16
  %ss.mark = alloca { ptr, i64, i64 }
  %t8 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %result_allowed_s12447 = getelementptr i8, ptr %__frame_base, i64 80  ; Result_Allowed in the activation record
  %result_wait_s12448 = getelementptr i8, ptr %__frame_base, i64 84  ; Result_Wait in the activation record
  %ss.mark.14 = alloca { ptr, i64, i64 }
  %t17 = alloca ptr
  %problem_s12452 = alloca [220 x i8], align 8  ; record type
  %ss.mark.42 = alloca { ptr, i64, i64 }
  %log_s12453 = alloca i8, align 4
  %skipped_s12454 = alloca i32
  %t51 = alloca i8  ; copy-in/copy-out temp
  %t54 = alloca i32  ; copy-in/copy-out temp
  %t62 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L66, label %L65, !prof !1  ; stack extent probe
L65:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L66
L66:
  ; Frame for nested function access
  %context_s12439 = getelementptr i8, ptr %__frame_base, i64 0
  store i64 %p0, ptr %context_s12439
  %key_s12440 = getelementptr i8, ptr %__frame_base, i64 8
  store {ptr, ptr} %p1, ptr %key_s12440
  %rate_s12441 = getelementptr i8, ptr %__frame_base, i64 24
  store double %p2, ptr %rate_s12441
  %burst_s12442 = getelementptr i8, ptr %__frame_base, i64 32
  store i32 %p3, ptr %burst_s12442
  %allowed_s12443 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %retry_after_s12444 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  %this__renamed_addr_s12445 = getelementptr i8, ptr %__frame_base, i64 40  ; renamed address slot in frame
  ; apply To_Buckets (function)
  %t7 = load i64, ptr %context_s12439
  store i64 %t7, ptr %t8  ; UC src
  %t9 = load ptr, ptr %t8  ; UC dst
  %t10 = icmp eq ptr %t9, null
  br i1 %t10, label %L67, label %L68, !prof !0
L67:
  br label %L69
L69:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; access check (null dereference)
  unreachable
L68:
  store ptr %t9, ptr %this__renamed_addr_s12445
  ; [sparrow-valkey-limits.adb:88:7]
  ; VAR Result_Allowed : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %result_allowed_s12447
  ; [sparrow-valkey-limits.adb:89:7]
  ; VAR Result_Wait : i32
  %t13 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t13, ptr %result_wait_s12448
  store i1 true, ptr @action_s12449.elab  ; Action body elaborated
  ; [sparrow-valkey-limits.adb:109:7]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  %ss.mark.entry.15 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.15, ptr %ss.mark.14
  ; -- setup exception handler for statement part
  %t16 = call ptr @__ada_master_current()
  store ptr %t16, ptr %t17
  br label %L71
L73:
  %t18 = load ptr, ptr %t17
  call void @__ada_master_unwind(ptr %t18)
  br label %L72
L71:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-valkey-limits.adb:110:10]
  ; CALL With_Connection
  ; apply With_Connection (procedure)
  %t19 = load ptr, ptr %this__renamed_addr_s12445  ; renamed address
  %t20 = getelementptr i8, ptr %t19, i64 0  ; field
  %t21 = load ptr, ptr %t20  ; .Links
  %t22 = icmp eq ptr %t21, null
  br i1 %t22, label %L75, label %L76, !prof !0
L75:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  %t24 = inttoptr i64 %t23 to ptr
  store ptr %t24, ptr @__current_exception  ; access check (null exclusion)
  %t25 = load ptr, ptr @__pending_detail
  store ptr %t25, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L73
L76:
  %t26 = getelementptr i8, ptr @action_s12449, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t26, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %__frame_base, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t30 = icmp eq ptr %a.data, null
  br i1 %t30, label %L77, label %L78, !prof !0
L77:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  %t32 = inttoptr i64 %t31 to ptr
  store ptr %t32, ptr @__current_exception  ; access check (null exclusion)
  %t33 = load ptr, ptr @__pending_detail
  store ptr %t33, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L73
L78:
  invoke void @sparrow__valkey__pools__with_connection_s2525652881(ptr %t21, {ptr, ptr} %fat)
          to label %L79 unwind label %L74
L79:
  ; -- normal exit: leave the protected frame
  br label %L70
L74:
  %t34 = landingpad { ptr, i32 }
          cleanup
  br label %L73
L72:
  ; -- EXCEPTION handler entry (L72)
  %t35 = call i64 @__ada_current_exception()
  %t36 = ptrtoint ptr @__exc.sparrow__valkey__connection_error to i64
  %t37 = icmp eq i64 %t35, %t36
  br i1 %t37, label %L81, label %L82
L82:
  %t38 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  %t39 = icmp eq i64 %t35, %t38
  br i1 %t39, label %L81, label %L80
L81:
  ; [sparrow-valkey-limits.adb:112:15]
  %t40 = getelementptr i8, ptr %problem_s12452, i64 0
  call void @llvm.memset.p0.i64(ptr %t40, i8 0, i64 20, i1 false)  ; cleared up to TEXT
  call void @__ada_occurrence_capture(ptr %problem_s12452)  ; the occurrence this handler handles
  ; [sparrow-valkey-limits.adb:113:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.43 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.43, ptr %ss.mark.42
  ; [sparrow-valkey-limits.adb:114:16]
  ; VAR Log : i8
  ; [sparrow-valkey-limits.adb:115:16]
  ; VAR Skipped : i32
  ; [sparrow-valkey-limits.adb:117:16]
  ; CALL Due
  ; apply Due (procedure)
  %t44 = call i64 @sparrow__os__monotonic_s2385909576()
  %t45 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t46 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t47 = icmp sge i64 %t44, %t45
  %t48 = icmp sle i64 %t44, %t46
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L84, label %L83, !prof !1
L83:
  br label %L69  ; bound check
L84:
  %t52 = load i8, ptr %log_s12453
  store i8 %t52, ptr %t51  ; copy-in
  %t55 = load i32, ptr %skipped_s12454
  store i32 %t55, ptr %t54  ; copy-in
  %t56 = load i1, ptr @sparrow__valkey__limits__warnings__due_s2552860776.elab  ; access-before-elaboration flag of Due
  br i1 %t56, label %L86, label %L85, !prof !1
L85:
  br label %L87
L87:
  %t57 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t57)  ; subprogram body not yet elaborated
  unreachable
L86:
  %t59 = add i32 0, 0  ; static level
  %t60 = getelementptr i8, ptr @sparrow__valkey__limits__warnings, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t59, ptr %t60 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__valkey__limits__warnings)
  %t61 = call ptr @__ada_master_current()
  store ptr %t61, ptr %t62
  br label %L89
L91:
  %t63 = load ptr, ptr %t62
  call void @__ada_master_unwind(ptr %t63)
  br label %L90
L89:
  invoke void @sparrow__valkey__limits__warnings__due_s2552860776(ptr @sparrow__valkey__limits__warnings, i64 %t44, ptr %t51, ptr %t54)
          to label %L93 unwind label %L92
L93:
  %t64 = load i8, ptr %t51  ; copy-out
  %t67 = sext i8 %t64 to i32
  %t68 = icmp sge i32 %t67, 0
  %t69 = icmp sle i32 %t67, 1
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L95, label %L94, !prof !1
L94:
  %t71 = ptrtoint ptr @__exc.constraint_error to i64
  %t72 = inttoptr i64 %t71 to ptr
  store ptr %t72, ptr @__current_exception  ; bound check
  %t73 = load ptr, ptr @__pending_detail
  store ptr %t73, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L91
L95:
  store i8 %t64, ptr %log_s12453  ; OUT param copy-back
  %t74 = load i32, ptr %t54  ; copy-out
  %t77 = icmp sge i32 %t74, 0
  %t78 = icmp sle i32 %t74, 2147483647
  %t79 = and i1 %t77, %t78
  br i1 %t79, label %L97, label %L96, !prof !1
L96:
  %t80 = ptrtoint ptr @__exc.constraint_error to i64
  %t81 = inttoptr i64 %t80 to ptr
  store ptr %t81, ptr @__current_exception  ; bound check
  %t82 = load ptr, ptr @__pending_detail
  store ptr %t82, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L91
L97:
  store i32 %t74, ptr %skipped_s12454  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr @sparrow__valkey__limits__warnings)
  br label %L88
L92:
  %t83 = landingpad { ptr, i32 }
          cleanup
  br label %L91
L90:
  call void @__ada_prot_unlock(ptr @sparrow__valkey__limits__warnings)
  call void @__ada_reraise()
  unreachable
L88:
  ; [sparrow-valkey-limits.adb:118:16]
  ; IF statement
  ; -- evaluate condition
  %t84 = load i8, ptr %log_s12453
  %t85 = icmp ne i8 %t84, 0
  br i1 %t85, label %L99, label %L100  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L99:
  ; [sparrow-valkey-limits.adb:119:19]
  ; CALL Warning
  ; apply Warning (procedure)
  %t86 = getelementptr [45 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %t86, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr @.bnd3, 1
  ; apply To_Str (function)
  ; apply EXCEPTION_MESSAGE (function)
  %t90 = call {ptr, ptr} @__ada_exception_message(ptr %problem_s12452)
  %t91 = call {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t90)
  ; [sparrow-valkey-limits.adb:121:36]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t92 = load i32, ptr %skipped_s12454
  %t93 = add i32 0, 0
  %t94 = icmp sgt i32 %t92, %t93
  %t95 = zext i1 %t94 to i8
  %t96 = icmp ne i8 %t95, 0
  br i1 %t96, label %L102, label %L103  ; IF expression condition
L102:
  %t97 = getelementptr [6 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.98 = insertvalue {ptr, ptr} undef, ptr %t97, 0
  %fat.99 = insertvalue {ptr, ptr} %fat.data.98, ptr @.bnd4, 1
  ; apply Image (function)
  ; apply Long (type conversion)
  %t100 = load i32, ptr %skipped_s12454
  %t101 = sext i32 %t100 to i64
  %t102 = call {ptr, ptr} @sparrow__strings__image_s3903280918(i64 %t101)
  %t103 = getelementptr [29 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.104 = insertvalue {ptr, ptr} undef, ptr %t103, 0
  %fat.105 = insertvalue {ptr, ptr} %fat.data.104, ptr @.bnd5, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.99, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data.111 = extractvalue {ptr, ptr} %fat.99, 0
  %a.bounds.112 = extractvalue {ptr, ptr} %t102, 1
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.112, i32 0
  %a1.first.114 = load i32, ptr %a1.first.addr.113
  %a1.last.addr.115 = getelementptr inbounds i32, ptr %a.bounds.112, i32 1
  %a1.last.116 = load i32, ptr %a1.last.addr.115
  %a.data.117 = extractvalue {ptr, ptr} %t102, 0
  %a.bounds.118 = extractvalue {ptr, ptr} %fat.105, 1
  %a1.first.addr.119 = getelementptr inbounds i32, ptr %a.bounds.118, i32 0
  %a1.first.120 = load i32, ptr %a1.first.addr.119
  %a1.last.addr.121 = getelementptr inbounds i32, ptr %a.bounds.118, i32 1
  %a1.last.122 = load i32, ptr %a1.last.addr.121
  %a.data.123 = extractvalue {ptr, ptr} %fat.105, 0
  %t124 = sext i32 %a1.first to i64
  %t125 = sext i32 %a1.last to i64
  %t126 = sub i64 %t125, %t124
  %t127 = add i64 %t126, 1
  %t128 = icmp sgt i64 %t124, %t125
  %t129 = select i1 %t128, i64 0, i64 %t127
  %t130 = sext i32 %a1.first.114 to i64
  %t131 = sext i32 %a1.last.116 to i64
  %t132 = sub i64 %t131, %t130
  %t133 = add i64 %t132, 1
  %t134 = icmp sgt i64 %t130, %t131
  %t135 = select i1 %t134, i64 0, i64 %t133
  %t136 = add i64 %t129, %t135
  %t137 = sext i32 %a1.first.120 to i64
  %t138 = sext i32 %a1.last.122 to i64
  %t139 = sub i64 %t138, %t137
  %t140 = add i64 %t139, 1
  %t141 = icmp sgt i64 %t137, %t138
  %t142 = select i1 %t141, i64 0, i64 %t140
  %t143 = add i64 %t136, %t142
  %t144 = icmp eq i64 %t129, 0
  %t145 = select i1 %t144, i32 %a1.first.114, i32 %a1.first  ; result low (null-left → right's low)
  %t146 = icmp eq i64 %t136, 0
  %t147 = select i1 %t146, i32 %a1.first.120, i32 %t145  ; result low (null-left → right's low)
  %t148 = sext i32 %t147 to i64
  %t149 = add i64 %t148, %t143
  %t150 = sub i64 %t149, 1  ; low + total_len - 1
  %t151 = sext i32 %a1.last.122 to i64
  %t152 = select i1 %t146, i64 %t151, i64 %t150  ; result high (null-left → right's high)
  %t153 = icmp ne i64 %t143, 0
  %t155 = sext i32 2147483647 to i64
  %t156 = icmp sgt i64 %t152, %t155
  %t157 = and i1 %t156, %t153  ; upper-bound check (non-null result)
  br i1 %t157, label %L104, label %L105, !prof !0
L104:
  br label %L69  ; catenation result upper bound exceeds index subtype
L105:
  %a.block.bytes = add i64 %t143, 8  ; bounds and elements together
  %a.bounds.159 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.160 = getelementptr i8, ptr %a.bounds.159, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.160, ptr %a.data.111, i64 %t129, i1 false)
  %t161 = getelementptr i8, ptr %a.data.160, i64 %t129
  call void @llvm.memcpy.p0.p0.i64(ptr %t161, ptr %a.data.117, i64 %t135, i1 false)
  %t162 = add i64 %t129, %t135  ; past operand 2
  %t163 = getelementptr i8, ptr %a.data.160, i64 %t162
  call void @llvm.memcpy.p0.p0.i64(ptr %t163, ptr %a.data.123, i64 %t142, i1 false)
  %t164 = trunc i64 %t152 to i32
  %a1.first.addr.165 = getelementptr inbounds i32, ptr %a.bounds.159, i32 0
  store i32 %t147, ptr %a1.first.addr.165
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.159, i32 1
  store i32 %t164, ptr %a1.last.addr.166
  %fat.data.167 = insertvalue {ptr, ptr} undef, ptr %a.data.160, 0
  %fat.168 = insertvalue {ptr, ptr} %fat.data.167, ptr %a.bounds.159, 1
  br label %L106
L106:
  br label %L101
L103:
  %t169 = getelementptr [0 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.170 = insertvalue {ptr, ptr} undef, ptr %t169, 0
  %fat.171 = insertvalue {ptr, ptr} %fat.data.170, ptr @.bnd6, 1
  br label %L107
L107:
  br label %L101
L101:
  %t172 = phi {ptr, ptr} [ %fat.168, %L106 ], [ %fat.171, %L107 ]
  %a.bounds.173 = extractvalue {ptr, ptr} %fat.88, 1
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.175 = load i32, ptr %a1.first.addr.174
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %a.data.178 = extractvalue {ptr, ptr} %fat.88, 0
  %a.bounds.179 = extractvalue {ptr, ptr} %t91, 1
  %a1.first.addr.180 = getelementptr inbounds i32, ptr %a.bounds.179, i32 0
  %a1.first.181 = load i32, ptr %a1.first.addr.180
  %a1.last.addr.182 = getelementptr inbounds i32, ptr %a.bounds.179, i32 1
  %a1.last.183 = load i32, ptr %a1.last.addr.182
  %a.data.184 = extractvalue {ptr, ptr} %t91, 0
  %a.bounds.185 = extractvalue {ptr, ptr} %t172, 1
  %a1.first.addr.186 = getelementptr inbounds i32, ptr %a.bounds.185, i32 0
  %a1.first.187 = load i32, ptr %a1.first.addr.186
  %a1.last.addr.188 = getelementptr inbounds i32, ptr %a.bounds.185, i32 1
  %a1.last.189 = load i32, ptr %a1.last.addr.188
  %a.data.190 = extractvalue {ptr, ptr} %t172, 0
  %t191 = sext i32 %a1.first.175 to i64
  %t192 = sext i32 %a1.last.177 to i64
  %t193 = sub i64 %t192, %t191
  %t194 = add i64 %t193, 1
  %t195 = icmp sgt i64 %t191, %t192
  %t196 = select i1 %t195, i64 0, i64 %t194
  %t197 = sext i32 %a1.first.181 to i64
  %t198 = sext i32 %a1.last.183 to i64
  %t199 = sub i64 %t198, %t197
  %t200 = add i64 %t199, 1
  %t201 = icmp sgt i64 %t197, %t198
  %t202 = select i1 %t201, i64 0, i64 %t200
  %t203 = add i64 %t196, %t202
  %t204 = sext i32 %a1.first.187 to i64
  %t205 = sext i32 %a1.last.189 to i64
  %t206 = sub i64 %t205, %t204
  %t207 = add i64 %t206, 1
  %t208 = icmp sgt i64 %t204, %t205
  %t209 = select i1 %t208, i64 0, i64 %t207
  %t210 = add i64 %t203, %t209
  %t211 = icmp eq i64 %t196, 0
  %t212 = select i1 %t211, i32 %a1.first.181, i32 %a1.first.175  ; result low (null-left → right's low)
  %t213 = icmp eq i64 %t203, 0
  %t214 = select i1 %t213, i32 %a1.first.187, i32 %t212  ; result low (null-left → right's low)
  %t215 = sext i32 %t214 to i64
  %t216 = add i64 %t215, %t210
  %t217 = sub i64 %t216, 1  ; low + total_len - 1
  %t218 = sext i32 %a1.last.189 to i64
  %t219 = select i1 %t213, i64 %t218, i64 %t217  ; result high (null-left → right's high)
  %t220 = icmp ne i64 %t210, 0
  %t222 = sext i32 2147483647 to i64
  %t223 = icmp sgt i64 %t219, %t222
  %t224 = and i1 %t223, %t220  ; upper-bound check (non-null result)
  br i1 %t224, label %L108, label %L109, !prof !0
L108:
  br label %L69  ; catenation result upper bound exceeds index subtype
L109:
  %a.block.bytes.225 = add i64 %t210, 8  ; bounds and elements together
  %a.bounds.226 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.225)
  %a.data.227 = getelementptr i8, ptr %a.bounds.226, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.227, ptr %a.data.178, i64 %t196, i1 false)
  %t228 = getelementptr i8, ptr %a.data.227, i64 %t196
  call void @llvm.memcpy.p0.p0.i64(ptr %t228, ptr %a.data.184, i64 %t202, i1 false)
  %t229 = add i64 %t196, %t202  ; past operand 2
  %t230 = getelementptr i8, ptr %a.data.227, i64 %t229
  call void @llvm.memcpy.p0.p0.i64(ptr %t230, ptr %a.data.190, i64 %t209, i1 false)
  %t231 = trunc i64 %t219 to i32
  %a1.first.addr.232 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  store i32 %t214, ptr %a1.first.addr.232
  %a1.last.addr.233 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  store i32 %t231, ptr %a1.last.addr.233
  %fat.data.234 = insertvalue {ptr, ptr} undef, ptr %a.data.227, 0
  %fat.235 = insertvalue {ptr, ptr} %fat.data.234, ptr %a.bounds.226, 1
  %t236 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t237 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t238 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t239 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t240 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t241 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  call void @sparrow__logs__warning_s3689801159({ptr, ptr} %fat.235, {ptr, ptr} %t236, {ptr, ptr} %t237, {ptr, ptr} %t238, {ptr, ptr} %t239, {ptr, ptr} %t240, {ptr, ptr} %t241)
  br label %L98
L100:
  br label %L98
  ; -- END IF
L98:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.42
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-valkey-limits.adb:125:13]
  ; ASSIGN Result_Allowed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %result_allowed_s12447  ; assignment
  ; [sparrow-valkey-limits.adb:126:13]
  ; ASSIGN Result_Wait :=
  %t245 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t245, ptr %result_wait_s12448  ; assignment
  br label %L70
L80:
  call void @__ada_reraise()
  unreachable
L70:
  %ss.mark.held.247 = load { ptr, i64, i64 }, ptr %ss.mark.14
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.247)  ; secondary stack master left
  ; [sparrow-valkey-limits.adb:128:7]
  ; ASSIGN Allowed :=
  %t248 = load i8, ptr %result_allowed_s12447
  store i8 %t248, ptr %allowed_s12443  ; assignment
  ; [sparrow-valkey-limits.adb:129:7]
  ; ASSIGN Retry_After :=
  %t250 = load i32, ptr %result_wait_s12448
  store i32 %t250, ptr %retry_after_s12444  ; assignment
  %ss.mark.held.252 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.252)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Action (nested)
  ; [sparrow-valkey-limits.adb:91:7]
; ============================================================
define void @action_s12449(ptr %__parent_frame, ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %answer_s12451 = alloca [22 x i8], align 8  ; record type
  %t145 = alloca i176, align 8  ; the result came back as a value
  %t163 = alloca i176, align 8  ; the result came back as a value
  %t183 = alloca i176, align 8  ; the result came back as a value
  %t200 = alloca i176, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L111, label %L110, !prof !1  ; stack extent probe
L110:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L111
L111:
  %__frame.context_s12439 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.key_s12440 = getelementptr i8, ptr %__parent_frame, i64 8
  %__frame.rate_s12441 = getelementptr i8, ptr %__parent_frame, i64 24
  %__frame.burst_s12442 = getelementptr i8, ptr %__parent_frame, i64 32
  %__frame.this__renamed_addr_s12445 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.this_s12446 = getelementptr i8, ptr %__parent_frame, i64 48
  %__frame.result_allowed_s12447 = getelementptr i8, ptr %__parent_frame, i64 80
  %__frame.result_wait_s12448 = getelementptr i8, ptr %__parent_frame, i64 84
  %link_s12450 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey-limits.adb:92:10]
  ; VAR Answer : ptr
  %t7 = getelementptr i8, ptr %answer_s12451, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 22, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %answer_s12451, i64 0
  %t10 = getelementptr i8, ptr %t8, i64 0  ; Kind default
  store i8 4, ptr %t10
  %t11 = getelementptr i8, ptr %t8, i64 1  ; Item
  %t13 = getelementptr i8, ptr %t11, i64 0  ; Kind default
  store i8 6, ptr %t13
  %t14 = add i32 0, 0
  %t15 = getelementptr i8, ptr %t11, i64 9  ; Number default
  %t16 = sext i32 %t14 to i64
  store i64 %t16, ptr %t15
  %t17 = add i32 0, 1
  %t20 = icmp sge i32 %t17, 1
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L113, label %L112, !prof !1
L112:
  br label %L114
L114:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L113:
  %t24 = getelementptr i8, ptr %t11, i64 17  ; Next default
  store i32 %t17, ptr %t24
  %t25 = getelementptr i8, ptr %t11, i64 1  ; Text
  %t26 = add i32 0, 1
  %t29 = icmp sge i32 %t26, 1
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L116, label %L115, !prof !1
L115:
  br label %L114  ; bound check
L116:
  %t32 = getelementptr i8, ptr %t25, i64 0  ; First default
  store i32 %t26, ptr %t32
  %t33 = add i32 0, 0
  %t36 = icmp sge i32 %t33, 0
  %t37 = icmp sle i32 %t33, 2147483647
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L118, label %L117, !prof !1
L117:
  br label %L114  ; bound check
L118:
  %t39 = getelementptr i8, ptr %t25, i64 4  ; Last default
  store i32 %t33, ptr %t39
  ; [sparrow-valkey-limits.adb:94:10]
  ; CALL Start
  ; apply Start (procedure)
  %t41 = getelementptr [4 x i8], ptr @.str7, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t41, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd7, 1
  call void @sparrow__valkey__start_s3122384204(ptr %link_s12450, {ptr, ptr} %fat)
  ; [sparrow-valkey-limits.adb:94:32]
  ; CALL Add
  ; apply Add (procedure)
  %t45 = load {ptr, ptr}, ptr @sparrow__valkey__limits__take_script
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12450, {ptr, ptr} %t45)
  ; [sparrow-valkey-limits.adb:94:57]
  ; CALL Add
  ; apply Add (procedure)
  %t47 = add i32 0, 1
  %t48 = sext i32 %t47 to i64
  call void @sparrow__valkey__add_s2330552799(ptr %link_s12450, i64 %t48)
  ; [sparrow-valkey-limits.adb:95:10]
  ; CALL Add
  ; apply Add (procedure)
  ; apply To_Str (function)
  %t50 = load ptr, ptr %__frame.this__renamed_addr_s12445  ; renamed address
  %t51 = getelementptr i8, ptr %t50, i64 8  ; field
  %t52 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t51)
  %t53 = load {ptr, ptr}, ptr %__frame.key_s12440
  %a.bounds = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t52, 0
  %a.bounds.60 = extractvalue {ptr, ptr} %t53, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.60, i32 1
  %a1.last.64 = load i32, ptr %a1.last.addr.63
  %a.data.65 = extractvalue {ptr, ptr} %t53, 0
  %t66 = sext i32 %a1.first to i64
  %t67 = sext i32 %a1.last to i64
  %t68 = sub i64 %t67, %t66
  %t69 = add i64 %t68, 1
  %t70 = icmp sgt i64 %t66, %t67
  %t71 = select i1 %t70, i64 0, i64 %t69
  %t72 = sext i32 %a1.first.62 to i64
  %t73 = sext i32 %a1.last.64 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %t78 = add i64 %t71, %t77
  %t79 = icmp eq i64 %t71, 0
  %t80 = select i1 %t79, i32 %a1.first.62, i32 %a1.first  ; result low (null-left → right's low)
  %t81 = sext i32 %t80 to i64
  %t82 = add i64 %t81, %t78
  %t83 = sub i64 %t82, 1  ; low + total_len - 1
  %t84 = sext i32 %a1.last.64 to i64
  %t85 = select i1 %t79, i64 %t84, i64 %t83  ; result high (null-left → right's high)
  %t86 = icmp ne i64 %t78, 0
  %t88 = sext i32 2147483647 to i64
  %t89 = icmp sgt i64 %t85, %t88
  %t90 = and i1 %t89, %t86  ; upper-bound check (non-null result)
  br i1 %t90, label %L119, label %L120, !prof !0
L119:
  br label %L114  ; catenation result upper bound exceeds index subtype
L120:
  %a.block.bytes = add i64 %t78, 8  ; bounds and elements together
  %a.bounds.92 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.93 = getelementptr i8, ptr %a.bounds.92, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.93, ptr %a.data, i64 %t71, i1 false)
  %t94 = getelementptr i8, ptr %a.data.93, i64 %t71
  call void @llvm.memcpy.p0.p0.i64(ptr %t94, ptr %a.data.65, i64 %t77, i1 false)
  %t95 = trunc i64 %t85 to i32
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.92, i32 0
  store i32 %t80, ptr %a1.first.addr.96
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.92, i32 1
  store i32 %t95, ptr %a1.last.addr.97
  %fat.data.98 = insertvalue {ptr, ptr} undef, ptr %a.data.93, 0
  %fat.99 = insertvalue {ptr, ptr} %fat.data.98, ptr %a.bounds.92, 1
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12450, {ptr, ptr} %fat.99)
  ; [sparrow-valkey-limits.adb:96:10]
  ; CALL Add
  ; apply Add (procedure)
  ; apply To_Str (function)
  %t102 = load double, ptr %__frame.rate_s12441
  %t103 = call {ptr, ptr} @__ada_real_image(double %t102, i32 14, i1 true)  ; 'IMAGE
  %t104 = call {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t103)
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12450, {ptr, ptr} %t104)
  ; [sparrow-valkey-limits.adb:96:56]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Long (type conversion)
  %t106 = load i32, ptr %__frame.burst_s12442
  %t107 = sext i32 %t106 to i64
  call void @sparrow__valkey__add_s2330552799(ptr %link_s12450, i64 %t107)
  ; [sparrow-valkey-limits.adb:97:10]
  ; CALL Read_Reply
  ; apply Read_Reply (procedure)
  call void @sparrow__valkey__read_reply_s3166641221(ptr %link_s12450, ptr %answer_s12451)
  ; [sparrow-valkey-limits.adb:98:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Kind (function)
  %t111 = call i8 @sparrow__valkey__kind_s3476721760(ptr %answer_s12451)
  %t113 = icmp eq i8 %t111, 1
  %t114 = zext i1 %t113 to i8
  %t115 = icmp ne i8 %t114, 0
  br i1 %t115, label %L122, label %L123  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L122:
  ; [sparrow-valkey-limits.adb:99:13]
  ; RAISE sparrow__valkey__command_error
  ; apply To_String (function)
  ; apply Text (function)
  %t118 = call {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr %link_s12450, ptr %answer_s12451)
  %t119 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t118)
  call void @__ada_pend_message({ptr, ptr} %t119)
  %t120 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  call void @__ada_raise(i64 %t120)  ; raise statement
  unreachable

  ; -- ELSIF #1
  ; [sparrow-valkey-limits.adb:100:10]
L123:
  ; apply Kind (function)
  %t122 = call i8 @sparrow__valkey__kind_s3476721760(ptr %answer_s12451)
  %t124 = icmp ne i8 %t122, 5
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br label %Lorelse_check126
Lorelse_check126:
  br i1 %t126, label %Lorelse_done125, label %Lorelse_right124
Lorelse_right124:
  ; apply Count (function)
  %t128 = call i32 @sparrow__valkey__count_s2509566663(ptr %answer_s12451)
  %t129 = add i32 0, 2
  %t130 = icmp ne i32 %t128, %t129
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br label %Lorelse_merge127
Lorelse_merge127:
  br label %Lorelse_done125
Lorelse_done125:
  %t133 = phi i1 [ true, %Lorelse_check126 ], [ %t132, %Lorelse_merge127 ]
  %t134 = zext i1 %t133 to i8
  %t135 = icmp ne i8 %t134, 0
  br label %Lorelse_check130
Lorelse_check130:
  br i1 %t135, label %Lorelse_done129, label %Lorelse_right128
Lorelse_right128:
  ; apply Kind (function)
  ; apply Item (function)
  %t138 = add i32 0, 1
  %t141 = icmp sge i32 %t138, 1
  %t142 = icmp sle i32 %t138, 2147483647
  %t143 = and i1 %t141, %t142
  br i1 %t143, label %L132, label %L131, !prof !1
L131:
  br label %L114  ; bound check
L132:
  %t144 = call i176 @sparrow__valkey__item_s4082070171(ptr %link_s12450, ptr %answer_s12451, i32 %t138)
  store i176 %t144, ptr %t145, align 8
  %t146 = call i8 @sparrow__valkey__kind_s3476721760(ptr %t145)
  %t148 = icmp ne i8 %t146, 2
  %t149 = zext i1 %t148 to i8
  %t150 = icmp ne i8 %t149, 0
  br label %Lorelse_merge133
Lorelse_merge133:
  br label %Lorelse_done129
Lorelse_done129:
  %t151 = phi i1 [ true, %Lorelse_check130 ], [ %t150, %Lorelse_merge133 ]
  %t152 = zext i1 %t151 to i8
  %t153 = icmp ne i8 %t152, 0
  br label %Lorelse_check136
Lorelse_check136:
  br i1 %t153, label %Lorelse_done135, label %Lorelse_right134
Lorelse_right134:
  ; apply Kind (function)
  ; apply Item (function)
  %t156 = add i32 0, 2
  %t159 = icmp sge i32 %t156, 1
  %t160 = icmp sle i32 %t156, 2147483647
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L138, label %L137, !prof !1
L137:
  br label %L114  ; bound check
L138:
  %t162 = call i176 @sparrow__valkey__item_s4082070171(ptr %link_s12450, ptr %answer_s12451, i32 %t156)
  store i176 %t162, ptr %t163, align 8
  %t164 = call i8 @sparrow__valkey__kind_s3476721760(ptr %t163)
  %t166 = icmp ne i8 %t164, 2
  %t167 = zext i1 %t166 to i8
  %t168 = icmp ne i8 %t167, 0
  br label %Lorelse_merge139
Lorelse_merge139:
  br label %Lorelse_done135
Lorelse_done135:
  %t169 = phi i1 [ true, %Lorelse_check136 ], [ %t168, %Lorelse_merge139 ]
  %t170 = zext i1 %t169 to i8
  %t171 = icmp ne i8 %t170, 0
  br i1 %t171, label %L140, label %L141  ; ELSIF cond
L140:
  ; [sparrow-valkey-limits.adb:103:13]
  ; RAISE sparrow__valkey__command_error
  %t172 = getelementptr [45 x i8], ptr @.str8, i64 0, i64 0
  store ptr %t172, ptr @__pending_detail  ; the next raise's message
  %t173 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  call void @__ada_raise(i64 %t173)  ; raise statement
  unreachable
L141:
  br label %L121
  ; -- END IF
L121:
  ; [sparrow-valkey-limits.adb:105:10]
  ; ASSIGN Result_Allowed :=
  ; apply Number (function)
  ; apply Item (function)
  %t176 = add i32 0, 1
  %t179 = icmp sge i32 %t176, 1
  %t180 = icmp sle i32 %t176, 2147483647
  %t181 = and i1 %t179, %t180
  br i1 %t181, label %L143, label %L142, !prof !1
L142:
  br label %L114  ; bound check
L143:
  %t182 = call i176 @sparrow__valkey__item_s4082070171(ptr %link_s12450, ptr %answer_s12451, i32 %t176)
  store i176 %t182, ptr %t183, align 8
  %t184 = call i64 @sparrow__valkey__number_s3390785695(ptr %t183)
  %t185 = add i32 0, 1
  %t187 = sext i32 %t185 to i64
  %t186 = icmp eq i64 %t184, %t187
  %t188 = zext i1 %t186 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t188, ptr %__frame.result_allowed_s12447  ; assignment
  ; [sparrow-valkey-limits.adb:106:10]
  ; ASSIGN Result_Wait :=
  ; apply NATURAL (type conversion)
  ; apply Number (function)
  ; apply Item (function)
  %t193 = add i32 0, 2
  %t196 = icmp sge i32 %t193, 1
  %t197 = icmp sle i32 %t193, 2147483647
  %t198 = and i1 %t196, %t197
  br i1 %t198, label %L145, label %L144, !prof !1
L144:
  br label %L114  ; bound check
L145:
  %t199 = call i176 @sparrow__valkey__item_s4082070171(ptr %link_s12450, ptr %answer_s12451, i32 %t193)
  store i176 %t199, ptr %t200, align 8
  %t201 = call i64 @sparrow__valkey__number_s3390785695(ptr %t200)
  %t202 = add i32 0, 31536000
  %t203 = sext i32 %t202 to i64
  %t204 = icmp slt i64 %t201, %t203
  %t190 = select i1 %t204, i64 %t201, i64 %t203  ; 'MIN
  %t207 = sext i32 0 to i64
  %t208 = sext i32 2147483647 to i64
  %t209 = icmp sge i64 %t190, %t207
  %t210 = icmp sle i64 %t190, %t208
  %t211 = and i1 %t209, %t210
  br i1 %t211, label %L147, label %L146, !prof !1
L146:
  br label %L114  ; bound check
L147:
  %t212 = trunc i64 %t190 to i32
  store i32 %t212, ptr %__frame.result_wait_s12448  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__valkey__limits___elab() {
entry:
  ; elaborate Take_Script
  %t5 = getelementptr [63 x i8], ptr @.str9, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd8, 1
  %t8 = getelementptr [92 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.9 = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat.10 = insertvalue {ptr, ptr} %fat.data.9, ptr @.bnd9, 1
  %t11 = getelementptr [64 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd10, 1
  %t14 = getelementptr [34 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.15 = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat.16 = insertvalue {ptr, ptr} %fat.data.15, ptr @.bnd11, 1
  %t17 = getelementptr [37 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.18 = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat.19 = insertvalue {ptr, ptr} %fat.data.18, ptr @.bnd12, 1
  %t20 = getelementptr [89 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.21 = insertvalue {ptr, ptr} undef, ptr %t20, 0
  %fat.22 = insertvalue {ptr, ptr} %fat.data.21, ptr @.bnd13, 1
  %t23 = getelementptr [33 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.24 = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat.25 = insertvalue {ptr, ptr} %fat.data.24, ptr @.bnd14, 1
  %t26 = getelementptr [52 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.27 = insertvalue {ptr, ptr} undef, ptr %t26, 0
  %fat.28 = insertvalue {ptr, ptr} %fat.data.27, ptr @.bnd15, 1
  %t29 = getelementptr [60 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.30 = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat.31 = insertvalue {ptr, ptr} %fat.data.30, ptr @.bnd16, 1
  %t32 = getelementptr [82 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr @.bnd17, 1
  %t35 = getelementptr [81 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr @.bnd18, 1
  %t38 = getelementptr [22 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.39 = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat.40 = insertvalue {ptr, ptr} %fat.data.39, ptr @.bnd19, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.47 = extractvalue {ptr, ptr} %fat.10, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %a.data.52 = extractvalue {ptr, ptr} %fat.10, 0
  %a.bounds.53 = extractvalue {ptr, ptr} %fat.13, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %a.data.58 = extractvalue {ptr, ptr} %fat.13, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %fat.16, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %a.data.64 = extractvalue {ptr, ptr} %fat.16, 0
  %a.bounds.65 = extractvalue {ptr, ptr} %fat.19, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %a.data.70 = extractvalue {ptr, ptr} %fat.19, 0
  %a.bounds.71 = extractvalue {ptr, ptr} %fat.22, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %a.data.76 = extractvalue {ptr, ptr} %fat.22, 0
  %a.bounds.77 = extractvalue {ptr, ptr} %fat.25, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %a.data.82 = extractvalue {ptr, ptr} %fat.25, 0
  %a.bounds.83 = extractvalue {ptr, ptr} %fat.28, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %a.data.88 = extractvalue {ptr, ptr} %fat.28, 0
  %a.bounds.89 = extractvalue {ptr, ptr} %fat.31, 1
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.89, i32 0
  %a1.first.91 = load i32, ptr %a1.first.addr.90
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last.93 = load i32, ptr %a1.last.addr.92
  %a.data.94 = extractvalue {ptr, ptr} %fat.31, 0
  %a.bounds.95 = extractvalue {ptr, ptr} %fat.34, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %a.data.100 = extractvalue {ptr, ptr} %fat.34, 0
  %a.bounds.101 = extractvalue {ptr, ptr} %fat.37, 1
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.101, i32 0
  %a1.first.103 = load i32, ptr %a1.first.addr.102
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.101, i32 1
  %a1.last.105 = load i32, ptr %a1.last.addr.104
  %a.data.106 = extractvalue {ptr, ptr} %fat.37, 0
  %a.bounds.107 = extractvalue {ptr, ptr} %fat.40, 1
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.107, i32 0
  %a1.first.109 = load i32, ptr %a1.first.addr.108
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.107, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %a.data.112 = extractvalue {ptr, ptr} %fat.40, 0
  %t113 = sext i32 %a1.first to i64
  %t114 = sext i32 %a1.last to i64
  %t115 = sub i64 %t114, %t113
  %t116 = add i64 %t115, 1
  %t117 = icmp sgt i64 %t113, %t114
  %t118 = select i1 %t117, i64 0, i64 %t116
  %t119 = sext i32 %a1.first.49 to i64
  %t120 = sext i32 %a1.last.51 to i64
  %t121 = sub i64 %t120, %t119
  %t122 = add i64 %t121, 1
  %t123 = icmp sgt i64 %t119, %t120
  %t124 = select i1 %t123, i64 0, i64 %t122
  %t125 = add i64 %t118, %t124
  %t126 = sext i32 %a1.first.55 to i64
  %t127 = sext i32 %a1.last.57 to i64
  %t128 = sub i64 %t127, %t126
  %t129 = add i64 %t128, 1
  %t130 = icmp sgt i64 %t126, %t127
  %t131 = select i1 %t130, i64 0, i64 %t129
  %t132 = add i64 %t125, %t131
  %t133 = sext i32 %a1.first.61 to i64
  %t134 = sext i32 %a1.last.63 to i64
  %t135 = sub i64 %t134, %t133
  %t136 = add i64 %t135, 1
  %t137 = icmp sgt i64 %t133, %t134
  %t138 = select i1 %t137, i64 0, i64 %t136
  %t139 = add i64 %t132, %t138
  %t140 = sext i32 %a1.first.67 to i64
  %t141 = sext i32 %a1.last.69 to i64
  %t142 = sub i64 %t141, %t140
  %t143 = add i64 %t142, 1
  %t144 = icmp sgt i64 %t140, %t141
  %t145 = select i1 %t144, i64 0, i64 %t143
  %t146 = add i64 %t139, %t145
  %t147 = sext i32 %a1.first.73 to i64
  %t148 = sext i32 %a1.last.75 to i64
  %t149 = sub i64 %t148, %t147
  %t150 = add i64 %t149, 1
  %t151 = icmp sgt i64 %t147, %t148
  %t152 = select i1 %t151, i64 0, i64 %t150
  %t153 = add i64 %t146, %t152
  %t154 = sext i32 %a1.first.79 to i64
  %t155 = sext i32 %a1.last.81 to i64
  %t156 = sub i64 %t155, %t154
  %t157 = add i64 %t156, 1
  %t158 = icmp sgt i64 %t154, %t155
  %t159 = select i1 %t158, i64 0, i64 %t157
  %t160 = add i64 %t153, %t159
  %t161 = sext i32 %a1.first.85 to i64
  %t162 = sext i32 %a1.last.87 to i64
  %t163 = sub i64 %t162, %t161
  %t164 = add i64 %t163, 1
  %t165 = icmp sgt i64 %t161, %t162
  %t166 = select i1 %t165, i64 0, i64 %t164
  %t167 = add i64 %t160, %t166
  %t168 = sext i32 %a1.first.91 to i64
  %t169 = sext i32 %a1.last.93 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = add i64 %t167, %t173
  %t175 = sext i32 %a1.first.97 to i64
  %t176 = sext i32 %a1.last.99 to i64
  %t177 = sub i64 %t176, %t175
  %t178 = add i64 %t177, 1
  %t179 = icmp sgt i64 %t175, %t176
  %t180 = select i1 %t179, i64 0, i64 %t178
  %t181 = add i64 %t174, %t180
  %t182 = sext i32 %a1.first.103 to i64
  %t183 = sext i32 %a1.last.105 to i64
  %t184 = sub i64 %t183, %t182
  %t185 = add i64 %t184, 1
  %t186 = icmp sgt i64 %t182, %t183
  %t187 = select i1 %t186, i64 0, i64 %t185
  %t188 = add i64 %t181, %t187
  %t189 = sext i32 %a1.first.109 to i64
  %t190 = sext i32 %a1.last.111 to i64
  %t191 = sub i64 %t190, %t189
  %t192 = add i64 %t191, 1
  %t193 = icmp sgt i64 %t189, %t190
  %t194 = select i1 %t193, i64 0, i64 %t192
  %t195 = add i64 %t188, %t194
  %t196 = icmp eq i64 %t118, 0
  %t197 = select i1 %t196, i32 %a1.first.49, i32 %a1.first  ; result low (null-left → right's low)
  %t198 = icmp eq i64 %t125, 0
  %t199 = select i1 %t198, i32 %a1.first.55, i32 %t197  ; result low (null-left → right's low)
  %t200 = icmp eq i64 %t132, 0
  %t201 = select i1 %t200, i32 %a1.first.61, i32 %t199  ; result low (null-left → right's low)
  %t202 = icmp eq i64 %t139, 0
  %t203 = select i1 %t202, i32 %a1.first.67, i32 %t201  ; result low (null-left → right's low)
  %t204 = icmp eq i64 %t146, 0
  %t205 = select i1 %t204, i32 %a1.first.73, i32 %t203  ; result low (null-left → right's low)
  %t206 = icmp eq i64 %t153, 0
  %t207 = select i1 %t206, i32 %a1.first.79, i32 %t205  ; result low (null-left → right's low)
  %t208 = icmp eq i64 %t160, 0
  %t209 = select i1 %t208, i32 %a1.first.85, i32 %t207  ; result low (null-left → right's low)
  %t210 = icmp eq i64 %t167, 0
  %t211 = select i1 %t210, i32 %a1.first.91, i32 %t209  ; result low (null-left → right's low)
  %t212 = icmp eq i64 %t174, 0
  %t213 = select i1 %t212, i32 %a1.first.97, i32 %t211  ; result low (null-left → right's low)
  %t214 = icmp eq i64 %t181, 0
  %t215 = select i1 %t214, i32 %a1.first.103, i32 %t213  ; result low (null-left → right's low)
  %t216 = icmp eq i64 %t188, 0
  %t217 = select i1 %t216, i32 %a1.first.109, i32 %t215  ; result low (null-left → right's low)
  %t218 = sext i32 %t217 to i64
  %t219 = add i64 %t218, %t195
  %t220 = sub i64 %t219, 1  ; low + total_len - 1
  %t221 = sext i32 %a1.last.111 to i64
  %t222 = select i1 %t216, i64 %t221, i64 %t220  ; result high (null-left → right's high)
  %t223 = icmp ne i64 %t195, 0
  %t225 = sext i32 2147483647 to i64
  %t226 = icmp sgt i64 %t222, %t225
  %t227 = and i1 %t226, %t223  ; upper-bound check (non-null result)
  br i1 %t227, label %L150, label %L151, !prof !0
L150:
  br label %L152
L152:
  %t228 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t228)  ; catenation result upper bound exceeds index subtype
  unreachable
L151:
  %a.block.bytes = add i64 %t195, 8  ; bounds and elements together
  %a.bounds.230 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.231 = getelementptr i8, ptr %a.bounds.230, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.231, ptr %a.data, i64 %t118, i1 false)
  %t232 = getelementptr i8, ptr %a.data.231, i64 %t118
  call void @llvm.memcpy.p0.p0.i64(ptr %t232, ptr %a.data.52, i64 %t124, i1 false)
  %t233 = add i64 %t118, %t124  ; past operand 2
  %t234 = getelementptr i8, ptr %a.data.231, i64 %t233
  call void @llvm.memcpy.p0.p0.i64(ptr %t234, ptr %a.data.58, i64 %t131, i1 false)
  %t235 = add i64 %t233, %t131  ; past operand 3
  %t236 = getelementptr i8, ptr %a.data.231, i64 %t235
  call void @llvm.memcpy.p0.p0.i64(ptr %t236, ptr %a.data.64, i64 %t138, i1 false)
  %t237 = add i64 %t235, %t138  ; past operand 4
  %t238 = getelementptr i8, ptr %a.data.231, i64 %t237
  call void @llvm.memcpy.p0.p0.i64(ptr %t238, ptr %a.data.70, i64 %t145, i1 false)
  %t239 = add i64 %t237, %t145  ; past operand 5
  %t240 = getelementptr i8, ptr %a.data.231, i64 %t239
  call void @llvm.memcpy.p0.p0.i64(ptr %t240, ptr %a.data.76, i64 %t152, i1 false)
  %t241 = add i64 %t239, %t152  ; past operand 6
  %t242 = getelementptr i8, ptr %a.data.231, i64 %t241
  call void @llvm.memcpy.p0.p0.i64(ptr %t242, ptr %a.data.82, i64 %t159, i1 false)
  %t243 = add i64 %t241, %t159  ; past operand 7
  %t244 = getelementptr i8, ptr %a.data.231, i64 %t243
  call void @llvm.memcpy.p0.p0.i64(ptr %t244, ptr %a.data.88, i64 %t166, i1 false)
  %t245 = add i64 %t243, %t166  ; past operand 8
  %t246 = getelementptr i8, ptr %a.data.231, i64 %t245
  call void @llvm.memcpy.p0.p0.i64(ptr %t246, ptr %a.data.94, i64 %t173, i1 false)
  %t247 = add i64 %t245, %t173  ; past operand 9
  %t248 = getelementptr i8, ptr %a.data.231, i64 %t247
  call void @llvm.memcpy.p0.p0.i64(ptr %t248, ptr %a.data.100, i64 %t180, i1 false)
  %t249 = add i64 %t247, %t180  ; past operand 10
  %t250 = getelementptr i8, ptr %a.data.231, i64 %t249
  call void @llvm.memcpy.p0.p0.i64(ptr %t250, ptr %a.data.106, i64 %t187, i1 false)
  %t251 = add i64 %t249, %t187  ; past operand 11
  %t252 = getelementptr i8, ptr %a.data.231, i64 %t251
  call void @llvm.memcpy.p0.p0.i64(ptr %t252, ptr %a.data.112, i64 %t194, i1 false)
  %t253 = trunc i64 %t222 to i32
  %a1.first.addr.254 = getelementptr inbounds i32, ptr %a.bounds.230, i32 0
  store i32 %t217, ptr %a1.first.addr.254
  %a1.last.addr.255 = getelementptr inbounds i32, ptr %a.bounds.230, i32 1
  store i32 %t253, ptr %a1.last.addr.255
  %fat.data.256 = insertvalue {ptr, ptr} undef, ptr %a.data.231, 0
  %fat.257 = insertvalue {ptr, ptr} %fat.data.256, ptr %a.bounds.230, 1
  %a.bounds.258 = extractvalue {ptr, ptr} %fat.257, 1
  %a1.first.addr.259 = getelementptr inbounds i32, ptr %a.bounds.258, i32 0
  %a1.first.260 = load i32, ptr %a1.first.addr.259
  %a1.last.addr.261 = getelementptr inbounds i32, ptr %a.bounds.258, i32 1
  %a1.last.262 = load i32, ptr %a1.last.addr.261
  %a1.first.addr.263 = getelementptr inbounds i32, ptr %a.bounds.258, i32 0
  %a1.first.264 = load i32, ptr %a1.first.addr.263
  %a1.last.addr.265 = getelementptr inbounds i32, ptr %a.bounds.258, i32 1
  %a1.last.266 = load i32, ptr %a1.last.addr.265
  %t267 = sext i32 %a1.first.264 to i64
  %t268 = sext i32 %a1.last.266 to i64
  %t269 = sub i64 %t268, %t267
  %t270 = add i64 %t269, 1
  %t271 = icmp sgt i64 %t267, %t268
  %t272 = select i1 %t271, i64 0, i64 %t270
  %t273 = call ptr @__ada_allocate (i64 %t272)
  %a.data.274 = extractvalue {ptr, ptr} %fat.257, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t273, ptr %a.data.274, i64 %t272, i1 false)
  %t275 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.276 = getelementptr inbounds i32, ptr %t275, i32 0
  store i32 %a1.first.260, ptr %a1.first.addr.276
  %a1.last.addr.277 = getelementptr inbounds i32, ptr %t275, i32 1
  store i32 %a1.last.262, ptr %a1.last.addr.277
  %fat.data.278 = insertvalue {ptr, ptr} undef, ptr %t273, 0
  %fat.279 = insertvalue {ptr, ptr} %fat.data.278, ptr %t275, 1
  store {ptr, ptr} %fat.279, ptr @sparrow__valkey__limits__take_script
  ; elaborate Warnings
  %t280 = getelementptr i8, ptr @sparrow__valkey__limits__warnings, i64 0
  call void @__ada_prot_init(ptr %t280, ptr null, ptr null)
  %t282 = getelementptr i8, ptr %t280, i64 48  ; Warned default
  store i8 0, ptr %t282
  %t284 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t285 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t286 = fadd double 0.0, 0x3EE4F8B588E368F1  ; SMALL=1e-05
  %t287 = fdiv double 0x0000000000000000, %t286  ; value/ SMALL
  %t288 = call double @llvm.round.f64(double %t287)
  %t289 = fcmp oge double %t288, 0xC3E0000000000000
  %t290 = fcmp olt double %t288, 0x43E0000000000000
  %t291 = and i1 %t289, %t290
  br i1 %t291, label %L154, label %L153, !prof !1
L153:
  br label %L152  ; real value outside fixed representation
L154:
  %t292 = fptosi double %t288 to i64
  %t293 = icmp sge i64 %t292, %t284
  %t294 = icmp sle i64 %t292, %t285
  %t295 = and i1 %t293, %t294
  br i1 %t295, label %L156, label %L155, !prof !1
L155:
  br label %L152  ; bound check
L156:
  %t296 = getelementptr i8, ptr %t280, i64 49  ; Last default
  %t297 = fadd double 0.0, 0x3EE4F8B588E368F1  ; SMALL=1e-05
  %t298 = fdiv double 0x0000000000000000, %t297  ; value/ SMALL
  %t300 = call double @llvm.round.f64(double %t298)
  %t299 = fptosi double %t300 to i64
  store i64 %t299, ptr %t296
  %t301 = add i32 0, 0
  %t304 = icmp sge i32 %t301, 0
  %t305 = icmp sle i32 %t301, 2147483647
  %t306 = and i1 %t304, %t305
  br i1 %t306, label %L158, label %L157, !prof !1
L157:
  br label %L152  ; bound check
L158:
  %t307 = getelementptr i8, ptr %t280, i64 57  ; Quiet default
  store i32 %t301, ptr %t307
  store i1 true, ptr @sparrow__valkey__limits__warnings__due_s2552860776.elab  ; Due body elaborated
  ; controlled Ptr_Valkey_Buckets__COLLECTION
  store i1 true, ptr @sparrow__valkey__limits__buckets_s2368516084.elab  ; Buckets body elaborated
  store i1 true, ptr @sparrow__valkey__limits__take_s4026905166.elab  ; Take body elaborated
  store i1 true, ptr @sparrow__valkey__limits.elab  ; Limits body elaborated
  ret void
}


define void @sparrow__valkey__limits___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  store i32 1, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L159
L161:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L160
L159:
  br label %L163
L163:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L164 [ i32 1, label %L165 ]
L165:
  store i32 0, ptr %t1
  br label %L166
L166:
  %t8 = call ptr @__ada_chain_detach (ptr @sparrow__valkey__limits__ptr_valkey_buckets__collection)
  %t9 = icmp ne ptr %t8, null
  br i1 %t9, label %L167, label %L168
L167:
  %t10 = getelementptr i8, ptr %t8, i64 16
  invoke void @sparrow__valkey__limits__valkey_buckets.finalize(ptr %t10)
          to label %L169 unwind label %L162
L169:
  br label %L166
L168:
  br label %L163
L162:
  %t11 = landingpad { ptr, i32 }
          cleanup
  br label %L161
L160:
  store i8 1, ptr @__finalize_failed
  br label %L163
L164:
  %t12 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L170, label %L171, !prof !0
L170:
  br label %L172
L172:
  %t14 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t14)  ; a Finalize propagated an exception
  unreachable
L171:
  ret void
}

; String constants
@sparrow__valkey__limits.elab = linkonce_odr global i1 false
@sparrow__valkey__limits__buckets_s2368516084.elab = linkonce_odr global i1 false
@sparrow__valkey__limits__warnings__due_s2552860776.elab = linkonce_odr global i1 false
@sparrow__valkey__limits__take_s4026905166.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [6 x i8] c"limit:", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@__ada_pool.sparrow__valkey__limits__ptr_valkey_buckets = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__valkey__limits__ptr_valkey_buckets
@__ada_pool.sparrow__stores__bucket_store_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__stores__bucket_store_access
@action_s12449.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [45 x i8] c"rate limit not checked, request let through: ", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 45]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [6 x i8] c" (and ", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [29 x i8] c" more since the last warning)", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [4 x i8] c"EVAL", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [45 x i8] c"an unexpected reply to the rate limit script\00", align 2
@.str9 = private unnamed_addr constant [63 x i8] c"local rate = tonumber(ARGV[1]) local burst = tonumber(ARGV[2]) ", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 63]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [92 x i8] c"local time = redis.call('TIME') local now = tonumber(time[1]) + tonumber(time[2]) / 1000000 ", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 92]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [64 x i8] c"local saved = redis.call('HMGET', KEYS[1], 'tokens', 'updated') ", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 64]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [34 x i8] c"local tokens = tonumber(saved[1]) ", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [37 x i8] c"if tokens == nil then tokens = burst ", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 37]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [89 x i8] c"else tokens = math.min(burst, tokens + rate * math.max(0, now - tonumber(saved[2]))) end ", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 89]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [33 x i8] c"local allowed = 0 local wait = 0 ", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 33]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [52 x i8] c"if tokens >= 1 then tokens = tokens - 1 allowed = 1 ", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 52]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [60 x i8] c"else wait = math.max(1, math.ceil((1 - tokens) / rate)) end ", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 60]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [82 x i8] c"redis.call('HSET', KEYS[1], 'tokens', tostring(tokens), 'updated', tostring(now)) ", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 82]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [81 x i8] c"redis.call('PEXPIRE', KEYS[1], math.ceil((burst - tokens) / rate * 1000) + 1000) ", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 81]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [22 x i8] c"return {allowed, wait}", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L718, label %L717, !prof !1  ; stack extent probe
L717:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L718
L718:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L720, label %L719, !prof !1
L719:
  br label %L721
L721:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L720:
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
define linkonce_odr void @sparrow__valkey__server.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 81  ; Trust_File
  call void @sparrow__strings__str_unbound.finalize(ptr %t2)
  %t3 = getelementptr i8, ptr %t1, i64 52  ; Password
  call void @sparrow__strings__str_unbound.finalize(ptr %t3)
  %t4 = getelementptr i8, ptr %t1, i64 28  ; User
  call void @sparrow__strings__str_unbound.finalize(ptr %t4)
  %t5 = getelementptr i8, ptr %t1, i64 0  ; Host
  call void @sparrow__strings__str_unbound.finalize(ptr %t5)
  ret void
}

define linkonce_odr void @sparrow__valkey__limits__valkey_buckets.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 8  ; Prefix
  call void @sparrow__strings__str_unbound.finalize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L751
L753:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L752
L751:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L755 unwind label %L754
L755:
  br label %L756
L754:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L753
L752:
  store i8 1, ptr @__finalize_failed
  br label %L756
L756:
  ret void
}
declare ptr @sparrow__valkey__server_at_s2588335536({ptr, ptr}, {ptr, ptr}, i32)  ; SEPARATE-boundary callee
declare void @sparrow__valkey__start_s3122384204(ptr nonnull dereferenceable(538), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__valkey__add_s3122384204(ptr nonnull dereferenceable(538), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__valkey__add_s2330552799(ptr nonnull dereferenceable(538), i64)  ; SEPARATE-boundary callee
declare void @sparrow__valkey__read_reply_s3166641221(ptr nonnull dereferenceable(538), ptr nonnull dereferenceable(22))  ; SEPARATE-boundary callee
declare i8 @sparrow__valkey__kind_s3476721760(ptr nonnull readonly dereferenceable(22))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr nonnull readonly dereferenceable(538), ptr nonnull readonly dereferenceable(22))  ; SEPARATE-boundary callee
declare i32 @sparrow__valkey__count_s2509566663(ptr nonnull readonly dereferenceable(22))  ; SEPARATE-boundary callee
declare i176 @sparrow__valkey__item_s4082070171(ptr nonnull readonly dereferenceable(538), ptr nonnull readonly dereferenceable(22), i32)  ; SEPARATE-boundary callee
declare i64 @sparrow__valkey__number_s3390785695(ptr nonnull readonly dereferenceable(22))  ; SEPARATE-boundary callee
declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
define linkonce_odr void @sparrow__valkey__limits__take_s4026905166.link(ptr %__parent_frame, i64 %p0, {ptr, ptr} %p1, double %p2, i32 %p3, ptr nonnull noalias nocapture dereferenceable(1) %p4, ptr nonnull noalias nocapture dereferenceable(4) %p5) {
  tail call void @sparrow__valkey__limits__take_s4026905166(i64 %p0, {ptr, ptr} %p1, double %p2, i32 %p3, ptr nonnull noalias nocapture dereferenceable(1) %p4, ptr nonnull noalias nocapture dereferenceable(4) %p5)
  ret void
}
!7 = !{i8 0, i8 3}
