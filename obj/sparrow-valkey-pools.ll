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

define linkonce_odr void @__ada_reraise_occurrence(ptr %x) uwtable noinline cold {
entry:
  %id = load i64, ptr %x, align 1
  %null = icmp eq i64 %id, 0
  br i1 %null, label %none, label %live
none:
  ret void
live:
  %detail_at = getelementptr i8, ptr %x, i64 8
  %detail_word = load i64, ptr %detail_at, align 1
  %kept = icmp ne i64 %detail_word, 0
  br i1 %kept, label %shared, label %held
shared:
  %detail = inttoptr i64 %detail_word to ptr
  store ptr %detail, ptr @__pending_detail
  br label %raise
held:
  %length_at = getelementptr i8, ptr %x, i64 16
  %length32 = load i32, ptr %length_at, align 1
  %length = sext i32 %length32 to i64
  %text_at = getelementptr i8, ptr %x, i64 20
  call void @__ada_pend_text(ptr %text_at, i64 %length)
  br label %raise
raise:
  tail call void @__ada_raise(i64 %id)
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
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__valkey__connection_error = linkonce_odr constant [32 x i8] c"SPARROW.VALKEY.CONNECTION_ERROR\00"
@__exc.sparrow__valkey__command_error = linkonce_odr constant [29 x i8] c"SPARROW.VALKEY.COMMAND_ERROR\00"



; External Ada subprogram declarations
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

; Protected type: Lender

; Protected body: Lender

; Entry barrier of Borrow: RM 9.5.3 evaluates it under the lock,
; and an exception in it gives every queued caller PROGRAM_ERROR
define internal i1 @sparrow__valkey__pools__lender__borrow_s12613.bar(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__err) nounwind uwtable {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t34 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__valkey__pools__lender__size_s12612 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t7 = getelementptr i8, ptr %__po, i64 52
  %t9 = load i32, ptr %sparrow__valkey__pools__lender__size_s12612
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t9, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %sparrow__valkey__pools__lender__lent_s0 = alloca {ptr, ptr}  ; protected component, described where it lies
  store {ptr, ptr} %fat, ptr   %sparrow__valkey__pools__lender__lent_s0
  %t15 = getelementptr i8, ptr %__po, i64 48
  %t16 = load i32, ptr %t15  ; instance discriminant
  %t17 = sext i32 %t16 to i64
  %t20 = add i64 48, 4
  %t23 = sext i64 1 to i128
  %t24 = sext i64 %t17 to i128
  %t25 = sub i128 %t24, %t23
  %t26 = add i128 %t25, 1
  %t27 = icmp sgt i128 %t23, %t24
  %t28 = select i1 %t27, i128 0, i128 %t26
  %t29 = trunc i128 %t28 to i64
  %t30 = mul i64 1, %t29
  %t31 = add i64 %t20, %t30
  %t32 = getelementptr i8, ptr %__po, i64 %t31  ; placed field
  %sparrow__valkey__pools__lender__available_s0 = getelementptr i8, ptr %t32, i64 0  ; protected component, placed by the discriminants
  %t33 = call ptr @__ada_master_current()
  store ptr %t33, ptr %t34
  br label %L3
L5:
  %t35 = load ptr, ptr %t34
  call void @__ada_master_unwind(ptr %t35)
  br label %L4
L3:
  %t36 = load i32, ptr %sparrow__valkey__pools__lender__available_s0
  %t37 = add i32 0, 0
  %t38 = icmp sgt i32 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  ret i1 %t40
L4:
  %t41 = call i64 @__ada_current_exception()
  store i64 %t41, ptr %__err
  ret i1 0  ; the service loop turns this into PROGRAM_ERROR
}


; Entry body of Borrow: the servicing thread runs it under the lock,
; exactly as a caller runs a monitor accept body
define internal ptr @sparrow__valkey__pools__lender__borrow_s12613.ent(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__rv) nounwind uwtable {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t36 = alloca ptr  ; requeued call, if any
  %index_s12616 = alloca i64, align 8
  %t40 = alloca ptr
  %candidate_s12617 = alloca i32  ; loop parameter
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__valkey__pools__lender__size_s12612 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t7 = getelementptr i8, ptr %__po, i64 52
  %t9 = load i32, ptr %sparrow__valkey__pools__lender__size_s12612
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t9, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %sparrow__valkey__pools__lender__lent_s0 = alloca {ptr, ptr}  ; protected component, described where it lies
  store {ptr, ptr} %fat, ptr   %sparrow__valkey__pools__lender__lent_s0
  %t15 = getelementptr i8, ptr %__po, i64 48
  %t16 = load i32, ptr %t15  ; instance discriminant
  %t17 = sext i32 %t16 to i64
  %t20 = add i64 48, 4
  %t23 = sext i64 1 to i128
  %t24 = sext i64 %t17 to i128
  %t25 = sub i128 %t24, %t23
  %t26 = add i128 %t25, 1
  %t27 = icmp sgt i128 %t23, %t24
  %t28 = select i1 %t27, i128 0, i128 %t26
  %t29 = trunc i128 %t28 to i64
  %t30 = mul i64 1, %t29
  %t31 = add i64 %t20, %t30
  %t32 = getelementptr i8, ptr %__po, i64 %t31  ; placed field
  %sparrow__valkey__pools__lender__available_s0 = getelementptr i8, ptr %t32, i64 0  ; protected component, placed by the discriminants
  %t33 = getelementptr i8, ptr %__rv, i64 0
  %t34 = getelementptr i8, ptr %t33, i64 16  ; Rendezvous_Record.PARAMETER_BLOCK
  %t35 = load ptr, ptr %t34
  store ptr null, ptr %t36
  %t37 = getelementptr i64, ptr %t35, i64 0
  %t38 = load i64, ptr %t37
  store i64 %t38, ptr %index_s12616
  %t39 = call ptr @__ada_master_current()
  store ptr %t39, ptr %t40
  br label %L10
L12:
  %t41 = load ptr, ptr %t40
  call void @__ada_master_unwind(ptr %t41)
  br label %L11
L10:
  ; [sparrow-valkey-pools.adb:8:7]
  ; BLOCK (anonymous)
  ; [sparrow-valkey-pools.adb:10:10]
  ; FOR Candidate IN  ... LOOP
  ; -- storage for loop parameter Candidate
  ; -- compute range bounds
  %t43 = load i32, ptr %sparrow__valkey__pools__lender__size_s12612
  ; -- loop.entry: no iteration at all if the range is null
  %Candidate.range.null = icmp sgt i32 1, %t43
  br i1 %Candidate.range.null, label %L17, label %L14, !prof !5  ; -> loop.exit / loop.init
L14:
  store i32 1, ptr %candidate_s12617
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L15
L15:
  %t46 = load i32, ptr %candidate_s12617
  ; [sparrow-valkey-pools.adb:11:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Lent (symbol)
  %t47 = load {ptr, ptr}, ptr %sparrow__valkey__pools__lender__lent_s0
  %a.data = extractvalue {ptr, ptr} %t47, 0
  %a.bounds = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.50
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.52
  %t54 = load i32, ptr %candidate_s12617, !range !7
  %a.last = sext i32 %t54 to i64
  %t56 = sext i32 %a1.first to i64
  %t57 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t56  ; index - first
  %t59 = sub i64 %t57, %t56
  %t60 = add i64 %t59, 1
  %t61 = icmp slt i64 %t60, 1
  %index.room = select i1 %t61, i64 0, i64 %t60  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L19, label %L20, !prof !0
L19:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  %t65 = inttoptr i64 %t64 to ptr
  store ptr %t65, ptr @__current_exception  ; index check failed
  %t66 = load ptr, ptr @__pending_detail
  store ptr %t66, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L12
L20:
  %t67 = sext i32 %t54 to i64
  %t68 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t67, %t68  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t73 = icmp ne i8 %a.elt, 0
  %t74 = xor i1 %t73, 1
  %t72 = zext i1 %t74 to i8
  %t75 = icmp ne i8 %t72, 0
  br i1 %t75, label %L21, label %L22  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L21:
  ; [sparrow-valkey-pools.adb:12:16]
  ; ASSIGN indexed/slice :=
  %t76 = load {ptr, ptr}, ptr %sparrow__valkey__pools__lender__lent_s0
  %a.data.77 = extractvalue {ptr, ptr} %t76, 0
  %a.bounds.78 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t83 = load i32, ptr %candidate_s12617, !range !7
  %a.last.84 = sext i32 %t83 to i64
  %t85 = sext i32 %a1.first.80 to i64
  %t86 = sext i32 %a1.last.82 to i64
  %index.offset.87 = sub i64 %a.last.84, %t85  ; index - first
  %t88 = sub i64 %t86, %t85
  %t89 = add i64 %t88, 1
  %t90 = icmp slt i64 %t89, 1
  %index.room.91 = select i1 %t90, i64 0, i64 %t89  ; the elements
  %index.outside.92 = icmp uge i64 %index.offset.87, %index.room.91
  br i1 %index.outside.92, label %L23, label %L24, !prof !0
L23:
  %t93 = ptrtoint ptr @__exc.constraint_error to i64
  %t94 = inttoptr i64 %t93 to ptr
  store ptr %t94, ptr @__current_exception  ; index check failed
  %t95 = load ptr, ptr @__pending_detail
  store ptr %t95, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L12
L24:
  %t96 = sext i32 %t83 to i64
  %t97 = sext i32 %a1.first.80 to i64
  %elt.offset.98 = sub nsw i64 %t96, %t97  ; index - A'FIRST
  %a.elt.addr.99 = getelementptr inbounds i8, ptr %a.data.77, i64 %elt.offset.98  ; &A (I)
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %a.elt.addr.99  ; assignment
  ; [sparrow-valkey-pools.adb:13:16]
  ; ASSIGN Available :=
  %t101 = load i32, ptr %sparrow__valkey__pools__lender__available_s0
  %t102 = add i32 0, 1
  %t104 = sub nsw i32 %t101, %t102  ; wrapping here is erroneous or impossible
  %t108 = icmp sge i32 %t104, 0
  %t109 = icmp sle i32 %t104, 2147483647
  %t110 = and i1 %t108, %t109
  br i1 %t110, label %L26, label %L25, !prof !1
L25:
  %t111 = ptrtoint ptr @__exc.constraint_error to i64
  %t112 = inttoptr i64 %t111 to ptr
  store ptr %t112, ptr @__current_exception  ; bound check
  %t113 = load ptr, ptr @__pending_detail
  store ptr %t113, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L12
L26:
  store i32 %t104, ptr %sparrow__valkey__pools__lender__available_s0  ; assignment
  ; [sparrow-valkey-pools.adb:14:16]
  ; ASSIGN Index :=
  %t114 = load i32, ptr %candidate_s12617, !range !7
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t114, ptr %index_s12616  ; assignment
  ; [sparrow-valkey-pools.adb:15:16]
  ; RETURN completes accept
  %t116 = getelementptr i64, ptr %t35, i64 0
  %t117 = load i64, ptr %index_s12616
  store i64 %t117, ptr %t116  ; OUT param writeback
  br label %L9
L22:
  br label %L18
  ; -- END IF
L18:
  br label %L16
L16:
  %Candidate.at.last = icmp eq i32 %t46, %t43
  br i1 %Candidate.at.last, label %L17, label %L27  ; -> loop.exit / loop.inc
L27:
  %t119 = add nsw i32 %t46, 1
  store i32 %t119, ptr %candidate_s12617
  br label %L15
L17:
  ; [sparrow-valkey-pools.adb:18:10]
  ; RAISE program_error
  %t120 = ptrtoint ptr @__exc.program_error to i64
  %t121 = inttoptr i64 %t120 to ptr
  store ptr %t121, ptr @__current_exception  ; raise statement
  %t122 = load ptr, ptr @__pending_detail
  store ptr %t122, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L12
L11:
  %t123 = call i64 @__ada_current_exception()
  %t123_ep = getelementptr i8, ptr %t33, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %t123, ptr %t123_ep  ; bridge exception to caller
  %t124 = call ptr @__ada_message_export()
  %t124_mp = getelementptr i8, ptr %t33, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr %t124, ptr %t124_mp  ; and its message
  ret ptr null  ; the caller raises it from the record
L9:
  %t125 = load ptr, ptr %t36  ; requeued?
  ret ptr %t125
}


; ============================================================
; PROCEDURE Give_Back
  ; [sparrow-valkey-pools.adb:21:7]
; ============================================================
define void @sparrow__valkey__pools__lender__give_back_s2701081346(ptr %__po, i32 %p0) {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12618 = alloca i32
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__valkey__pools__lender__size_s12612 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t7 = getelementptr i8, ptr %__po, i64 52
  %t9 = load i32, ptr %sparrow__valkey__pools__lender__size_s12612
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t9, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %sparrow__valkey__pools__lender__lent_s0 = alloca {ptr, ptr}  ; protected component, described where it lies
  store {ptr, ptr} %fat, ptr   %sparrow__valkey__pools__lender__lent_s0
  %t15 = getelementptr i8, ptr %__po, i64 48
  %t16 = load i32, ptr %t15  ; instance discriminant
  %t17 = sext i32 %t16 to i64
  %t20 = add i64 48, 4
  %t23 = sext i64 1 to i128
  %t24 = sext i64 %t17 to i128
  %t25 = sub i128 %t24, %t23
  %t26 = add i128 %t25, 1
  %t27 = icmp sgt i128 %t23, %t24
  %t28 = select i1 %t27, i128 0, i128 %t26
  %t29 = trunc i128 %t28 to i64
  %t30 = mul i64 1, %t29
  %t31 = add i64 %t20, %t30
  %t32 = getelementptr i8, ptr %__po, i64 %t31  ; placed field
  %sparrow__valkey__pools__lender__available_s0 = getelementptr i8, ptr %t32, i64 0  ; protected component, placed by the discriminants
  store i32 %p0, ptr %index_s12618
  ; [sparrow-valkey-pools.adb:23:10]
  ; ASSIGN indexed/slice :=
  %t33 = load {ptr, ptr}, ptr %sparrow__valkey__pools__lender__lent_s0
  %a.data = extractvalue {ptr, ptr} %t33, 0
  %a.bounds = extractvalue {ptr, ptr} %t33, 1
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.36
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.38
  %t40 = load i32, ptr %index_s12618, !range !7
  %a.last = sext i32 %t40 to i64
  %t42 = sext i32 %a1.first to i64
  %t43 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t42  ; index - first
  %t45 = sub i64 %t43, %t42
  %t46 = add i64 %t45, 1
  %t47 = icmp slt i64 %t46, 1
  %index.room = select i1 %t47, i64 0, i64 %t46  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L30, label %L31, !prof !0
L30:
  br label %L32
L32:
  %t50 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t50)  ; index check failed
  unreachable
L31:
  %t51 = sext i32 %t40 to i64
  %t52 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t51, %t52  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %a.elt.addr  ; assignment
  ; [sparrow-valkey-pools.adb:24:10]
  ; ASSIGN Available :=
  %t56 = load i32, ptr %sparrow__valkey__pools__lender__available_s0
  %t57 = add i32 0, 1
  %t59 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t56, i32 %t57)
  %t60 = extractvalue {i32, i1} %t59, 0
  %t61 = extractvalue {i32, i1} %t59, 1
  br i1 %t61, label %L33, label %L34, !prof !0
L33:
  br label %L32  ; arithmetic overflow
L34:
  %t65 = icmp sge i32 %t60, 0
  %t66 = icmp sle i32 %t60, 2147483647
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L36, label %L35, !prof !1
L35:
  br label %L32  ; bound check
L36:
  store i32 %t60, ptr %sparrow__valkey__pools__lender__available_s0  ; assignment
  ret void
}


; ============================================================
; FUNCTION New_Pool
  ; [sparrow-valkey-pools.adb:29:4]
; ============================================================
define ptr @sparrow__valkey__pools__new_pool_s3074614369(ptr nonnull readonly nocapture dereferenceable(109) %p0, i32 %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %size_s12620 = alloca i32
  %result_s12621 = alloca ptr, align 8
  %t7 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_1
  %t8 = load i64, ptr @__rt_cbnd_1
  store i64 %t8, ptr %t7
  %t84 = alloca i32
  %t185 = alloca i32
  %t206 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t324 = alloca i64  ; element index
  %t363 = alloca [200 x i8]  ; array aggregate
  %t380 = alloca [200 x i8]  ; array aggregate
  %t454 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L38, label %L37, !prof !1  ; stack extent probe
L37:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L38
L38:
  %where_s12619 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %size_s12620
  ; [sparrow-valkey-pools.adb:30:7]
  ; CONST Result : ptr
  %t5 = load i32, ptr %size_s12620, !range !7
  %t6 = sext i32 %t5 to i64
  store i64 %t6, ptr @__rt_cbnd_1
  store i64 %t6, ptr %t7
  %t10 = load i64, ptr %t7
  %t13 = add i64 0, 4
  %t15 = add i64 %t13, 109
  %t18 = add i64 48, 4
  %t21 = sext i64 1 to i128
  %t22 = sext i64 %t10 to i128
  %t23 = sub i128 %t22, %t21
  %t24 = add i128 %t23, 1
  %t25 = icmp sgt i128 %t21, %t22
  %t26 = select i1 %t25, i128 0, i128 %t24
  %t27 = trunc i128 %t26 to i64
  %t28 = mul i64 1, %t27
  %t29 = add i64 %t18, %t28
  %t31 = add i64 %t29, 4
  %t32 = add i64 %t15, %t31
  %t35 = sext i64 1 to i128
  %t36 = sext i64 %t10 to i128
  %t37 = sub i128 %t36, %t35
  %t38 = add i128 %t37, 1
  %t39 = icmp sgt i128 %t35, %t36
  %t40 = select i1 %t39, i128 0, i128 %t38
  %t41 = trunc i128 %t40 to i64
  %t42 = mul i64 1, %t41
  %t43 = mul i64 %t42, 538  ; * element size
  %t44 = add i64 %t32, %t43
  %t9 = add i64 %t44, 0  ; size from the discriminant constraint
  %t45 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__valkey__pools__pool_access, i64 %t9)  ; collection pool
  call void @llvm.memset.p0.i64(ptr %t45, i8 0, i64 %t9, i1 false)  ; access subcomponents = null
  %t46 = load i64, ptr %t7
  %t47 = trunc i64 %t46 to i32
  %t50 = icmp sge i32 %t47, 1
  %t51 = icmp sle i32 %t47, 2147483647
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L40, label %L39, !prof !1
L39:
  br label %L41
L41:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t53)  ; bound check
  unreachable
L40:
  %t54 = getelementptr i8, ptr %t45, i64 0  ; field
  store i32 %t47, ptr %t54  ; .Size
  %t55 = load i64, ptr %t7
  %t56 = trunc i64 %t55 to i32
  %t59 = icmp sge i32 %t56, 1
  %t60 = icmp sle i32 %t56, 2147483647
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L43, label %L42, !prof !1
L42:
  br label %L41  ; bound check
L43:
  %t65 = icmp sge i32 1, 1
  %t66 = icmp sle i32 1, 2147483647
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L45, label %L44, !prof !1
L44:
  br label %L41  ; bound check
L45:
  %t69 = load i64, ptr %t7
  %t70 = trunc i64 %t69 to i32
  %t71 = icmp sgt i32 1, %t70
  br i1 %t71, label %L46, label %L47
L47:
  %t74 = icmp sge i32 1, 1
  %t75 = icmp sle i32 1, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L49, label %L48, !prof !1
L48:
  br label %L41  ; bound check
L49:
  %t79 = icmp sge i32 %t70, 1
  %t80 = icmp sle i32 %t70, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L51, label %L50, !prof !1
L50:
  br label %L41  ; bound check
L51:
  br label %L46
L46:
  %t82 = getelementptr i8, ptr %t45, i64 0  ; field
  %t83 = load i32, ptr %t82  ; .Size
  store i32 %t83, ptr %t84
  %t85 = getelementptr i8, ptr %t45, i64 0  ; Size disc bind
  %t86 = getelementptr i8, ptr %t45, i64 8  ; Where
  %t87 = add i32 0, 6379
  %t90 = icmp sge i32 %t87, 0
  %t91 = icmp sle i32 %t87, 65535
  %t92 = and i1 %t90, %t91
  br i1 %t92, label %L53, label %L52, !prof !1
L52:
  br label %L41  ; bound check
L53:
  %t93 = getelementptr i8, ptr %t86, i64 24  ; Port default
  store i32 %t87, ptr %t93
  %t94 = add i32 0, 0
  %t97 = icmp sge i32 %t94, 0
  %t98 = icmp sle i32 %t94, 2147483647
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L55, label %L54, !prof !1
L54:
  br label %L41  ; bound check
L55:
  %t100 = getelementptr i8, ptr %t86, i64 76  ; Database default
  store i32 %t94, ptr %t100
  %t102 = getelementptr i8, ptr %t86, i64 80  ; Use_Tls default
  store i8 0, ptr %t102
  %t103 = add i32 0, 5000
  %t106 = icmp sge i32 %t103, 1
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L57, label %L56, !prof !1
L56:
  br label %L41  ; bound check
L57:
  %t109 = getelementptr i8, ptr %t86, i64 105  ; Timeout default
  store i32 %t103, ptr %t109
  %t110 = getelementptr i8, ptr %t86, i64 0  ; Host
  %t111 = inttoptr i64 0 to ptr
  %t112 = getelementptr i8, ptr %t110, i64 4  ; Data default
  %t114 = icmp eq ptr %t111, null
  br i1 %t114, label %L59, label %L58
L58:
  %t115 = load {ptr, ptr}, ptr %t111
  br label %L60
L59:
  br label %L60
L60:
  %t113 = phi {ptr, ptr} [ %t115, %L58 ], [ zeroinitializer, %L59 ]
  store {ptr, ptr} %t113, ptr %t112
  %t116 = add i32 0, 0
  %t119 = icmp sge i32 %t116, 0
  %t120 = icmp sle i32 %t116, 2147483647
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L62, label %L61, !prof !1
L61:
  br label %L41  ; bound check
L62:
  %t122 = getelementptr i8, ptr %t110, i64 20  ; Last default
  store i32 %t116, ptr %t122
  %t123 = getelementptr i8, ptr %t86, i64 28  ; User
  %t124 = inttoptr i64 0 to ptr
  %t125 = getelementptr i8, ptr %t123, i64 4  ; Data default
  %t127 = icmp eq ptr %t124, null
  br i1 %t127, label %L64, label %L63
L63:
  %t128 = load {ptr, ptr}, ptr %t124
  br label %L65
L64:
  br label %L65
L65:
  %t126 = phi {ptr, ptr} [ %t128, %L63 ], [ zeroinitializer, %L64 ]
  store {ptr, ptr} %t126, ptr %t125
  %t129 = add i32 0, 0
  %t132 = icmp sge i32 %t129, 0
  %t133 = icmp sle i32 %t129, 2147483647
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L67, label %L66, !prof !1
L66:
  br label %L41  ; bound check
L67:
  %t135 = getelementptr i8, ptr %t123, i64 20  ; Last default
  store i32 %t129, ptr %t135
  %t136 = getelementptr i8, ptr %t86, i64 52  ; Password
  %t137 = inttoptr i64 0 to ptr
  %t138 = getelementptr i8, ptr %t136, i64 4  ; Data default
  %t140 = icmp eq ptr %t137, null
  br i1 %t140, label %L69, label %L68
L68:
  %t141 = load {ptr, ptr}, ptr %t137
  br label %L70
L69:
  br label %L70
L70:
  %t139 = phi {ptr, ptr} [ %t141, %L68 ], [ zeroinitializer, %L69 ]
  store {ptr, ptr} %t139, ptr %t138
  %t142 = add i32 0, 0
  %t145 = icmp sge i32 %t142, 0
  %t146 = icmp sle i32 %t142, 2147483647
  %t147 = and i1 %t145, %t146
  br i1 %t147, label %L72, label %L71, !prof !1
L71:
  br label %L41  ; bound check
L72:
  %t148 = getelementptr i8, ptr %t136, i64 20  ; Last default
  store i32 %t142, ptr %t148
  %t149 = getelementptr i8, ptr %t86, i64 81  ; Trust_File
  %t150 = inttoptr i64 0 to ptr
  %t151 = getelementptr i8, ptr %t149, i64 4  ; Data default
  %t153 = icmp eq ptr %t150, null
  br i1 %t153, label %L74, label %L73
L73:
  %t154 = load {ptr, ptr}, ptr %t150
  br label %L75
L74:
  br label %L75
L75:
  %t152 = phi {ptr, ptr} [ %t154, %L73 ], [ zeroinitializer, %L74 ]
  store {ptr, ptr} %t152, ptr %t151
  %t155 = add i32 0, 0
  %t158 = icmp sge i32 %t155, 0
  %t159 = icmp sle i32 %t155, 2147483647
  %t160 = and i1 %t158, %t159
  br i1 %t160, label %L77, label %L76, !prof !1
L76:
  br label %L41  ; bound check
L77:
  %t161 = getelementptr i8, ptr %t149, i64 20  ; Last default
  store i32 %t155, ptr %t161
  %t162 = getelementptr i8, ptr %t45, i64 120  ; Guard
  call void @__ada_prot_init(ptr %t162, ptr null, ptr @__prot.sparrow__valkey__pools__lender.entries)
  %t163 = load i32, ptr %t84
  %t166 = icmp sge i32 %t163, 1
  %t167 = icmp sle i32 %t163, 2147483647
  %t168 = and i1 %t166, %t167
  br i1 %t168, label %L79, label %L78, !prof !1
L78:
  br label %L41  ; bound check
L79:
  %t169 = getelementptr i8, ptr %t162, i64 48  ; field
  store i32 %t163, ptr %t169  ; .Size
  %t171 = load i32, ptr %t84
  %t172 = icmp sgt i32 1, %t171
  br i1 %t172, label %L80, label %L81
L81:
  %t175 = icmp sge i32 1, 1
  %t176 = icmp sle i32 1, 2147483647
  %t177 = and i1 %t175, %t176
  br i1 %t177, label %L83, label %L82, !prof !1
L82:
  br label %L41  ; bound check
L83:
  %t180 = icmp sge i32 %t171, 1
  %t181 = icmp sle i32 %t171, 2147483647
  %t182 = and i1 %t180, %t181
  br i1 %t182, label %L85, label %L84, !prof !1
L84:
  br label %L41  ; bound check
L85:
  br label %L80
L80:
  %t183 = getelementptr i8, ptr %t162, i64 48  ; field
  %t184 = load i32, ptr %t183  ; .Size
  store i32 %t184, ptr %t185
  %t186 = getelementptr i8, ptr %t162, i64 48  ; Size disc bind
  %t188 = load i32, ptr %t185
  %t189 = sext i32 1 to i64
  %t190 = sext i32 %t188 to i64
  %t191 = sub i64 %t190, %t189
  %t192 = add i64 %t191, 1
  %t193 = icmp sgt i64 %t189, %t190
  %t194 = select i1 %t193, i64 0, i64 %t192
  %t195 = mul i64 %t194, 1
  %t196 = icmp slt i64 %t195, 0
  %t197 = select i1 %t196, i64 0, i64 %t195
  %t198 = icmp ugt i64 %t197, 2147483647
  br i1 %t198, label %L86, label %L87, !prof !0
L86:
  br label %L88
L88:
  %t199 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t199)  ; aggregate size exceeds INTEGER range
  unreachable
L87:
  %stack.now.200 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.201 = ptrtoint ptr %stack.now.200 to i64
  %frame.reaches = sub i64 %stack.now.addr.201, %t197  ; where this frame reaches
  %stack.floor.203 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.204 = icmp ugt i64 %frame.reaches, %stack.floor.203
  br i1 %stack.fits.204, label %L90, label %L89, !prof !1  ; stack extent probe
L89:
  call void @__ada_stack_check(i64 %t197)  ; storage exhaustion check
  br label %L90
L90:
  %t205 = alloca i8, i64 %t197, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t205)
  %t207 = icmp sgt i32 1, %t188
  br i1 %t207, label %L94, label %L91, !prof !5  ; -> loop.exit / loop.init
L91:
  store i32 1, ptr %t206
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L92
L92:
  %t209 = load i32, ptr %t206
  %t210 = sub i32 %t209, 1
  %t212 = getelementptr i8, ptr %t205, i32 %t210
  store i8 0, ptr %t212
  br label %L93
L93:
  %t213 = icmp eq i32 %t209, %t188
  br i1 %t213, label %L94, label %L95  ; -> loop.exit / loop.inc
L95:
  %t214 = add nsw i32 %t209, 1
  store i32 %t214, ptr %t206
  br label %L92
L94:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t188, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t205, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t222 = icmp ne i32 1, 1
  br i1 %t222, label %L96, label %L97, !prof !0
L96:
  br label %L41  ; record component array default does not slide
L97:
  %t223 = getelementptr i8, ptr %t162, i64 52  ; Lent default
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.226
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.228
  %t230 = sext i32 %a1.first to i64
  %t231 = sext i32 %a1.last to i64
  %t232 = sub i64 %t231, %t230
  %t233 = add i64 %t232, 1
  %t234 = icmp sgt i64 %t230, %t231
  %t235 = select i1 %t234, i64 0, i64 %t233
  call void @llvm.memcpy.p0.p0.i64(ptr %t223, ptr %a.data, i64 %t235, i1 false)
  %t236 = load i32, ptr %t185
  %t237 = getelementptr i8, ptr %t162, i64 48
  %t238 = load i32, ptr %t237  ; instance discriminant
  %t239 = sext i32 %t238 to i64
  %t242 = add i64 48, 4
  %t245 = sext i64 1 to i128
  %t246 = sext i64 %t239 to i128
  %t247 = sub i128 %t246, %t245
  %t248 = add i128 %t247, 1
  %t249 = icmp sgt i128 %t245, %t246
  %t250 = select i1 %t249, i128 0, i128 %t248
  %t251 = trunc i128 %t250 to i64
  %t252 = mul i64 1, %t251
  %t253 = add i64 %t242, %t252
  %t254 = getelementptr i8, ptr %t162, i64 %t253  ; Available rt default
  store i32 %t236, ptr %t254
  %t256 = getelementptr i8, ptr %t162, i64 48  ; field
  %t257 = load i32, ptr %t256  ; .Size
  %t258 = icmp sgt i32 1, %t257
  br i1 %t258, label %L98, label %L99
L99:
  %t261 = icmp sge i32 1, 1
  %t262 = icmp sle i32 1, 2147483647
  %t263 = and i1 %t261, %t262
  br i1 %t263, label %L101, label %L100, !prof !1
L100:
  br label %L41  ; bound check
L101:
  %t266 = icmp sge i32 %t257, 1
  %t267 = icmp sle i32 %t257, 2147483647
  %t268 = and i1 %t266, %t267
  br i1 %t268, label %L103, label %L102, !prof !1
L102:
  br label %L41  ; bound check
L103:
  br label %L98
L98:
  %t269 = getelementptr i8, ptr %t45, i64 0  ; field
  %t270 = load i32, ptr %t269  ; .Size
  %t272 = getelementptr i8, ptr %t45, i64 0  ; field
  %t273 = load i32, ptr %t272  ; .Size
  %t274 = icmp sgt i32 1, %t273
  br i1 %t274, label %L104, label %L105
L105:
  %t277 = icmp sge i32 1, 1
  %t278 = icmp sle i32 1, 2147483647
  %t279 = and i1 %t277, %t278
  br i1 %t279, label %L107, label %L106, !prof !1
L106:
  br label %L41  ; bound check
L107:
  %t282 = icmp sge i32 %t273, 1
  %t283 = icmp sle i32 %t273, 2147483647
  %t284 = and i1 %t282, %t283
  br i1 %t284, label %L109, label %L108, !prof !1
L108:
  br label %L41  ; bound check
L109:
  br label %L104
L104:
  %t285 = getelementptr i8, ptr %t45, i64 0
  %t286 = load i32, ptr %t285  ; instance discriminant
  %t287 = sext i32 %t286 to i64
  %t290 = sext i64 1 to i128
  %t291 = sext i64 %t287 to i128
  %t292 = sub i128 %t291, %t290
  %t293 = add i128 %t292, 1
  %t294 = icmp sgt i128 %t290, %t291
  %t295 = select i1 %t294, i128 0, i128 %t293
  %t296 = trunc i128 %t295 to i64
  %t297 = mul i64 1, %t296
  %t298 = getelementptr i8, ptr %t45, i64 0
  %t299 = load i32, ptr %t298  ; instance discriminant
  %t300 = sext i32 %t299 to i64
  %t303 = add i64 0, 4
  %t305 = add i64 %t303, 109
  %t308 = add i64 48, 4
  %t311 = sext i64 1 to i128
  %t312 = sext i64 %t300 to i128
  %t313 = sub i128 %t312, %t311
  %t314 = add i128 %t313, 1
  %t315 = icmp sgt i128 %t311, %t312
  %t316 = select i1 %t315, i128 0, i128 %t314
  %t317 = trunc i128 %t316 to i64
  %t318 = mul i64 1, %t317
  %t319 = add i64 %t308, %t318
  %t321 = add i64 %t319, 4
  %t322 = add i64 %t305, %t321
  %t323 = getelementptr i8, ptr %t45, i64 %t322  ; Links
  %t326 = icmp uge i64 0, %t297
  br i1 %t326, label %L113, label %L110, !prof !5  ; -> loop.exit / loop.init
L110:
  store i64 0, ptr %t324
  %iteration.mark.327 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L111
L111:
  %t328 = load i64, ptr %t324
  %t329 = mul i64 %t328, 538
  %t330 = getelementptr i8, ptr %t323, i64 %t329
  %t332 = getelementptr i8, ptr %t330, i64 4  ; Socket default
  store i64 -1, ptr %t332
  %t334 = getelementptr i8, ptr %t330, i64 12  ; Use_Tls default
  store i8 0, ptr %t334
  %t335 = add i32 0, 0
  %t338 = icmp sge i32 %t335, 0
  %t339 = icmp sle i32 %t335, 2147483647
  %t340 = and i1 %t338, %t339
  br i1 %t340, label %L115, label %L114, !prof !1
L114:
  br label %L41  ; bound check
L115:
  %t341 = getelementptr i8, ptr %t330, i64 504  ; Argument_Sum default
  store i32 %t335, ptr %t341
  %t343 = getelementptr i8, ptr %t330, i64 508  ; Building default
  store i8 0, ptr %t343
  %t344 = add i32 0, 0
  %t347 = icmp sge i32 %t344, 0
  %t348 = icmp sle i32 %t344, 2147483647
  %t349 = and i1 %t347, %t348
  br i1 %t349, label %L117, label %L116, !prof !1
L116:
  br label %L41  ; bound check
L117:
  %t350 = getelementptr i8, ptr %t330, i64 509  ; Sent default
  store i32 %t344, ptr %t350
  %t351 = add i32 0, 0
  %t354 = icmp sge i32 %t351, 0
  %t355 = icmp sle i32 %t351, 2147483647
  %t356 = and i1 %t354, %t355
  br i1 %t356, label %L119, label %L118, !prof !1
L118:
  br label %L41  ; bound check
L119:
  %t357 = getelementptr i8, ptr %t330, i64 534  ; Taken default
  store i32 %t351, ptr %t357
  %t358 = getelementptr i8, ptr %t330, i64 13  ; Context
  %t360 = getelementptr i8, ptr %t358, i64 0  ; Handle default
  store i64 0, ptr %t360
  %t362 = getelementptr i8, ptr %t358, i64 8  ; Verify default
  store i8 0, ptr %t362
  call void @llvm.memset.p0.i64(ptr %t363, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t366 = icmp ne i32 1, 1
  br i1 %t366, label %L120, label %L121, !prof !0
L120:
  br label %L41  ; record component array default does not slide
L121:
  %t367 = getelementptr i8, ptr %t358, i64 9  ; Failure default
  call void @llvm.memcpy.p0.p0.i64(ptr %t367, ptr %t363, i64 200, i1 false)  ; Failure default memcpy
  %t368 = add i32 0, 0
  %t371 = icmp sge i32 %t368, 0
  %t372 = icmp sle i32 %t368, 200
  %t373 = and i1 %t371, %t372
  br i1 %t373, label %L123, label %L122, !prof !1
L122:
  br label %L41  ; bound check
L123:
  %t374 = getelementptr i8, ptr %t358, i64 209  ; Failure_Length default
  store i32 %t368, ptr %t374
  %t377 = getelementptr i8, ptr %t330, i64 226  ; Session
  %t379 = getelementptr i8, ptr %t377, i64 0  ; Handle default
  store i64 0, ptr %t379
  call void @llvm.memset.p0.i64(ptr %t380, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t383 = icmp ne i32 1, 1
  br i1 %t383, label %L124, label %L125, !prof !0
L124:
  br label %L41  ; record component array default does not slide
L125:
  %t384 = getelementptr i8, ptr %t377, i64 8  ; Failure default
  call void @llvm.memcpy.p0.p0.i64(ptr %t384, ptr %t380, i64 200, i1 false)  ; Failure default memcpy
  %t385 = add i32 0, 0
  %t388 = icmp sge i32 %t385, 0
  %t389 = icmp sle i32 %t385, 200
  %t390 = and i1 %t388, %t389
  br i1 %t390, label %L127, label %L126, !prof !1
L126:
  br label %L41  ; bound check
L127:
  %t391 = getelementptr i8, ptr %t377, i64 208  ; Failure_Length default
  store i32 %t385, ptr %t391
  %t394 = getelementptr i8, ptr %t330, i64 438  ; Name
  %t395 = inttoptr i64 0 to ptr
  %t396 = getelementptr i8, ptr %t394, i64 4  ; Data default
  %t398 = icmp eq ptr %t395, null
  br i1 %t398, label %L129, label %L128
L128:
  %t399 = load {ptr, ptr}, ptr %t395
  br label %L130
L129:
  br label %L130
L130:
  %t397 = phi {ptr, ptr} [ %t399, %L128 ], [ zeroinitializer, %L129 ]
  store {ptr, ptr} %t397, ptr %t396
  %t400 = add i32 0, 0
  %t403 = icmp sge i32 %t400, 0
  %t404 = icmp sle i32 %t400, 2147483647
  %t405 = and i1 %t403, %t404
  br i1 %t405, label %L132, label %L131, !prof !1
L131:
  br label %L41  ; bound check
L132:
  %t406 = getelementptr i8, ptr %t394, i64 20  ; Last default
  store i32 %t400, ptr %t406
  %t407 = getelementptr i8, ptr %t330, i64 462  ; Output
  %t408 = add i32 0, 0
  %t411 = icmp sge i32 %t408, 0
  %t412 = icmp sle i32 %t408, 2147483647
  %t413 = and i1 %t411, %t412
  br i1 %t413, label %L134, label %L133, !prof !1
L133:
  br label %L41  ; bound check
L134:
  %t414 = getelementptr i8, ptr %t407, i64 16  ; Length default
  store i32 %t408, ptr %t414
  %t416 = getelementptr i8, ptr %t407, i64 20  ; Overflowed default
  store i8 0, ptr %t416
  %t417 = getelementptr i8, ptr %t407, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t417  ; access default = null
  %t418 = getelementptr i8, ptr %t330, i64 483  ; Arguments
  %t419 = add i32 0, 0
  %t422 = icmp sge i32 %t419, 0
  %t423 = icmp sle i32 %t419, 2147483647
  %t424 = and i1 %t422, %t423
  br i1 %t424, label %L136, label %L135, !prof !1
L135:
  br label %L41  ; bound check
L136:
  %t425 = getelementptr i8, ptr %t418, i64 16  ; Length default
  store i32 %t419, ptr %t425
  %t427 = getelementptr i8, ptr %t418, i64 20  ; Overflowed default
  store i8 0, ptr %t427
  %t428 = getelementptr i8, ptr %t418, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t428  ; access default = null
  %t429 = getelementptr i8, ptr %t330, i64 513  ; Input
  %t430 = add i32 0, 0
  %t433 = icmp sge i32 %t430, 0
  %t434 = icmp sle i32 %t430, 2147483647
  %t435 = and i1 %t433, %t434
  br i1 %t435, label %L138, label %L137, !prof !1
L137:
  br label %L41  ; bound check
L138:
  %t436 = getelementptr i8, ptr %t429, i64 16  ; Length default
  store i32 %t430, ptr %t436
  %t438 = getelementptr i8, ptr %t429, i64 20  ; Overflowed default
  store i8 0, ptr %t438
  %t439 = getelementptr i8, ptr %t429, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t439  ; access default = null
  br label %L112
L112:
  %t440 = add nuw i64 %t328, 1
  store i64 %t440, ptr %t324
  %t441 = icmp ult i64 %t440, %t297
  br i1 %t441, label %L111, label %L113
L113:
  call void @sparrow__valkey__pools__pool.initialize(ptr %t45)
  store ptr %t45, ptr %result_s12621
  ; [sparrow-valkey-pools.adb:32:7]
  ; ASSIGN .Where :=
  %t442 = load ptr, ptr %result_s12621
  %t443 = icmp eq ptr %t442, null
  br i1 %t443, label %L139, label %L140, !prof !0
L139:
  br label %L41  ; access check (null dereference)
L140:
  %t444 = getelementptr i8, ptr %t442, i64 8  ; field
  %stack.now.447 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.448 = ptrtoint ptr %stack.now.447 to i64
  %frame.reaches.449 = sub i64 %stack.now.addr.448, 109  ; where this frame reaches
  %stack.floor.450 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.451 = icmp ugt i64 %frame.reaches.449, %stack.floor.450
  br i1 %stack.fits.451, label %L142, label %L141, !prof !1  ; stack extent probe
L141:
  call void @__ada_stack_check(i64 109)  ; storage exhaustion check
  br label %L142
L142:
  %t452 = alloca i8, i64 109, align 16  ; anonymous object of an assignment
  call void asm sideeffect "", "r"(ptr %t452)
  call void @llvm.memcpy.p0.p0.i64(ptr %t452, ptr %where_s12619, i64 109, i1 false)
  call void @sparrow__valkey__server.adjust(ptr %t452)
  %t453 = call ptr @__ada_master_current()
  store ptr %t453, ptr %t454
  br label %L143
L145:
  %t455 = load ptr, ptr %t454
  call void @__ada_master_unwind(ptr %t455)
  br label %L144
L143:
  invoke void @sparrow__valkey__server.finalize(ptr %t444)
          to label %L147 unwind label %L146
L147:
  call void @llvm.memcpy.p0.p0.i64(ptr %t444, ptr %t452, i64 109, i1 false)
  invoke void @sparrow__valkey__server.adjust(ptr %t444)
          to label %L148 unwind label %L146
L148:
  invoke void @sparrow__valkey__server.finalize(ptr %t452)
          to label %L149 unwind label %L146
L149:
  br label %L150
L146:
  %t456 = landingpad { ptr, i32 }
          cleanup
  br label %L145
L144:
  store i8 1, ptr @__finalize_failed
  br label %L150
L150:
  %t457 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t458 = icmp ne i8 %t457, 0
  br i1 %t458, label %L151, label %L152, !prof !0
L151:
  br label %L153
L153:
  %t459 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t459)  ; Finalize or Adjust propagated an exception in an assignment
  unreachable
L152:
  ; [sparrow-valkey-pools.adb:33:7]
  ; RETURN from New_Pool
  %t460 = load ptr, ptr %result_s12621
  ret ptr %t460
}


; ============================================================
; PROCEDURE With_Connection
  ; [sparrow-valkey-pools.adb:36:4]
; ============================================================
define void @sparrow__valkey__pools__with_connection_s2525652881(ptr %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %this_s12622 = alloca ptr
  %action_s12623 = alloca {ptr, ptr}
  %index_s12624 = alloca i32
  %t10 = alloca [1 x i64]  ; entry call parameters
  %link__renamed_addr_s12625 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t92 = alloca ptr
  %t108 = alloca ptr
  %t141 = alloca [220 x i8]  ; what a bare raise raises again
  %t164 = alloca ptr
  %t175 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L155, label %L154, !prof !1  ; stack extent probe
L154:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L155
L155:
  store ptr %p0, ptr %this_s12622
  store {ptr, ptr} %p1, ptr %action_s12623
  ; [sparrow-valkey-pools.adb:39:7]
  ; VAR Index : i32
  ; [sparrow-valkey-pools.adb:41:7]
  ; CALL Borrow
  ; apply Borrow (symbol)
  ; Entry call: Borrow
  %t5 = load ptr, ptr %this_s12622
  %t6 = icmp eq ptr %t5, null
  br i1 %t6, label %L156, label %L157, !prof !0
L156:
  br label %L158
L158:
  %t7 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t7)  ; access check (null dereference)
  unreachable
L157:
  %t8 = getelementptr i8, ptr %t5, i64 120  ; field
  %t9 = call ptr @llvm.stacksave.p0()
  %t12 = load i32, ptr %index_s12624
  %t13 = sext i32 %t12 to i64
  %t14 = getelementptr i64, ptr %t10, i64 0
  store i64 %t13, ptr %t14
  %t15 = add i32 1, 0  ; static level of the master in hand
  %t16 = getelementptr i8, ptr %t8, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t15, ptr %t16 monotonic, align 4  ; the level its bodies read
  %t17 = add i32 0, 0  ; entry index (simple entry)
  %t18 = sext i32 %t17 to i64
  %t19 = add i64 0, 9223372036854775807  ; no deadline
  %t20 = call i8 @__ada_prot_entry_call(ptr %t8, i64 %t18, ptr %t10, i64 %t19)
  %t21 = load ptr, ptr @__self_task
  %t22 = icmp ne ptr %t21, null
  br i1 %t22, label %L160, label %L159
L160:
  %t23 = getelementptr i8, ptr %t21, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t24 = load atomic i8, ptr %t23 monotonic, align 1
  %t25 = icmp ne i8 %t24, 0
  br i1 %t25, label %L161, label %L159, !prof !0
L161:
  br label %L162
L162:
  %t26 = ptrtoint ptr @__exc.abort to i64
  call void @__ada_raise(i64 %t26)  ; an aborted task completes here, unwinding to its body
  unreachable
L159:
  %t27 = getelementptr i64, ptr %t10, i64 0
  %t28 = load i64, ptr %t27
  %t29 = trunc i64 %t28 to i32
  %t32 = icmp sge i32 %t29, 1
  %t33 = icmp sle i32 %t29, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L164, label %L163, !prof !1
L163:
  br label %L158  ; bound check
L164:
  store i32 %t29, ptr %index_s12624  ; OUT param copy-back
  call void @llvm.stackrestore.p0(ptr %t9)
  ; [sparrow-valkey-pools.adb:42:7]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  %t35 = load ptr, ptr %this_s12622
  %t36 = icmp eq ptr %t35, null
  br i1 %t36, label %L165, label %L166, !prof !0
L165:
  br label %L158  ; access check (null dereference)
L166:
  %t37 = getelementptr i8, ptr %t35, i64 0
  %t38 = load i32, ptr %t37  ; instance discriminant
  %t39 = sext i32 %t38 to i64
  %t42 = add i64 0, 4
  %t44 = add i64 %t42, 109
  %t47 = add i64 48, 4
  %t50 = sext i64 1 to i128
  %t51 = sext i64 %t39 to i128
  %t52 = sub i128 %t51, %t50
  %t53 = add i128 %t52, 1
  %t54 = icmp sgt i128 %t50, %t51
  %t55 = select i1 %t54, i128 0, i128 %t53
  %t56 = trunc i128 %t55 to i64
  %t57 = mul i64 1, %t56
  %t58 = add i64 %t47, %t57
  %t60 = add i64 %t58, 4
  %t61 = add i64 %t44, %t60
  %t62 = getelementptr i8, ptr %t35, i64 %t61  ; placed field
  %t65 = getelementptr i8, ptr %t35, i64 0  ; field
  %t66 = load i32, ptr %t65  ; .Size
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t66, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.75
  %t77 = load i32, ptr %index_s12624
  %a.last = sext i32 %t77 to i64
  %t79 = sext i32 %a1.first to i64
  %t80 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t79  ; index - first
  %t82 = sub i64 %t80, %t79
  %t83 = add i64 %t82, 1
  %t84 = icmp slt i64 %t83, 1
  %index.room = select i1 %t84, i64 0, i64 %t83  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L167, label %L168, !prof !0
L167:
  br label %L158  ; index check failed
L168:
  %t87 = sext i32 %t77 to i64
  %t88 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t87, %t88  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [538 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %link__renamed_addr_s12625
  ; -- setup exception handler for statement part
  %t91 = call ptr @__ada_master_current()
  store ptr %t91, ptr %t92
  br label %L170
L172:
  %t93 = load ptr, ptr %t92
  call void @__ada_master_unwind(ptr %t93)
  br label %L171
L170:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-valkey-pools.adb:45:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Connected (function)
  %t94 = load ptr, ptr %link__renamed_addr_s12625  ; renamed address
  %t95 = invoke i8 @sparrow__valkey__is_connected_s3243197883(ptr %t94)
          to label %L175 unwind label %L173
L175:
  %t97 = icmp ne i8 %t95, 0
  %t98 = xor i1 %t97, 1
  %t96 = zext i1 %t98 to i8
  %t99 = icmp ne i8 %t96, 0
  br i1 %t99, label %L176, label %L177  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L176:
  ; [sparrow-valkey-pools.adb:46:13]
  ; CALL Connect
  ; apply Connect (procedure)
  %t100 = load ptr, ptr %link__renamed_addr_s12625  ; renamed address
  %t101 = load ptr, ptr %this_s12622
  %t102 = icmp eq ptr %t101, null
  br i1 %t102, label %L178, label %L179, !prof !0
L178:
  %t103 = ptrtoint ptr @__exc.constraint_error to i64
  %t104 = inttoptr i64 %t103 to ptr
  store ptr %t104, ptr @__current_exception  ; access check (null dereference)
  %t105 = load ptr, ptr @__pending_detail
  store ptr %t105, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L172
L179:
  %t106 = getelementptr i8, ptr %t101, i64 8  ; field
  invoke void @sparrow__valkey__connect_s2833065568(ptr %t100, ptr %t106)
          to label %L180 unwind label %L173
L180:
  br label %L174
L177:
  br label %L174
  ; -- END IF
L174:
  ; [sparrow-valkey-pools.adb:48:10]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  ; -- setup exception handler for statement part
  %t107 = call ptr @__ada_master_current()
  store ptr %t107, ptr %t108
  br label %L182
L184:
  %t109 = load ptr, ptr %t108
  call void @__ada_master_unwind(ptr %t109)
  br label %L183
L182:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-valkey-pools.adb:49:13]
  ; apply Action (symbol)
  %t110 = load {ptr, ptr}, ptr %action_s12623
  %a.data.111 = extractvalue {ptr, ptr} %t110, 0
  %a.bounds.112 = extractvalue {ptr, ptr} %t110, 1
  %t113 = icmp eq ptr %a.data.111, null
  br i1 %t113, label %L186, label %L187, !prof !0
L186:
  %t114 = ptrtoint ptr @__exc.constraint_error to i64
  %t115 = inttoptr i64 %t114 to ptr
  store ptr %t115, ptr @__current_exception  ; access check (null dereference)
  %t116 = load ptr, ptr @__pending_detail
  store ptr %t116, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L184
L187:
  %t117 = load ptr, ptr %link__renamed_addr_s12625  ; renamed address
  invoke void %a.data.111(ptr %a.bounds.112, ptr %t117)
          to label %L188 unwind label %L185
L188:
  ; -- normal exit: leave the protected frame
  br label %L181
L185:
  %t118 = landingpad { ptr, i32 }
          cleanup
  br label %L184
L183:
  ; -- EXCEPTION handler entry (L183)
  %t119 = call i64 @__ada_current_exception()
  %t120 = ptrtoint ptr @__exc.sparrow__valkey__connection_error to i64
  %t121 = icmp eq i64 %t119, %t120
  br i1 %t121, label %L190, label %L189
L190:
  ; [sparrow-valkey-pools.adb:52:16]
  ; CALL Connect
  ; apply Connect (procedure)
  %t122 = load ptr, ptr %link__renamed_addr_s12625  ; renamed address
  %t123 = load ptr, ptr %this_s12622
  %t124 = icmp eq ptr %t123, null
  br i1 %t124, label %L191, label %L192, !prof !0
L191:
  %t125 = ptrtoint ptr @__exc.constraint_error to i64
  %t126 = inttoptr i64 %t125 to ptr
  store ptr %t126, ptr @__current_exception  ; access check (null dereference)
  %t127 = load ptr, ptr @__pending_detail
  store ptr %t127, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L172
L192:
  %t128 = getelementptr i8, ptr %t123, i64 8  ; field
  invoke void @sparrow__valkey__connect_s2833065568(ptr %t122, ptr %t128)
          to label %L193 unwind label %L173
L193:
  ; [sparrow-valkey-pools.adb:53:16]
  ; apply Action (symbol)
  %t129 = load {ptr, ptr}, ptr %action_s12623
  %a.data.130 = extractvalue {ptr, ptr} %t129, 0
  %a.bounds.131 = extractvalue {ptr, ptr} %t129, 1
  %t132 = icmp eq ptr %a.data.130, null
  br i1 %t132, label %L194, label %L195, !prof !0
L194:
  %t133 = ptrtoint ptr @__exc.constraint_error to i64
  %t134 = inttoptr i64 %t133 to ptr
  store ptr %t134, ptr @__current_exception  ; access check (null dereference)
  %t135 = load ptr, ptr @__pending_detail
  store ptr %t135, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L172
L195:
  %t136 = load ptr, ptr %link__renamed_addr_s12625  ; renamed address
  invoke void %a.data.130(ptr %a.bounds.131, ptr %t136)
          to label %L196 unwind label %L173
L196:
  br label %L181
L189:
  br label %L172  ; reraise into the enclosing frame
L181:
  ; -- normal exit: leave the protected frame
  br label %L169
L173:
  %t137 = landingpad { ptr, i32 }
          cleanup
  br label %L172
L171:
  ; -- EXCEPTION handler entry (L171)
  %t138 = call i64 @__ada_current_exception()
  %t139 = ptrtoint ptr @__exc.abort to i64
  %t140 = icmp eq i64 %t138, %t139
  br i1 %t140, label %L197, label %L198, !prof !0
L198:
  call void @__ada_occurrence_capture(ptr %t141)  ; the occurrence this handler handles
  ; [sparrow-valkey-pools.adb:57:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Connected (function)
  %t142 = load ptr, ptr %link__renamed_addr_s12625  ; renamed address
  %t143 = call i8 @sparrow__valkey__is_connected_s3243197883(ptr %t142)
  %t144 = icmp ne i8 %t143, 0
  br label %Landthen_check202
Landthen_check202:
  br i1 %t144, label %Landthen_right200, label %Landthen_done201
Landthen_right200:
  ; apply Replies_Due (function)
  %t145 = load ptr, ptr %link__renamed_addr_s12625  ; renamed address
  %t146 = call i32 @sparrow__valkey__replies_due_s4181397617(ptr %t145)
  %t147 = add i32 0, 0
  %t148 = icmp sgt i32 %t146, %t147
  %t149 = zext i1 %t148 to i8
  %t150 = icmp ne i8 %t149, 0
  br label %Landthen_merge203
Landthen_merge203:
  br label %Landthen_done201
Landthen_done201:
  %t151 = phi i1 [ false, %Landthen_check202 ], [ %t150, %Landthen_merge203 ]
  %t152 = zext i1 %t151 to i8
  %t153 = icmp ne i8 %t152, 0
  br i1 %t153, label %L204, label %L205  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L204:
  ; [sparrow-valkey-pools.adb:58:16]
  ; CALL Close
  ; apply Close (procedure)
  %t154 = load ptr, ptr %link__renamed_addr_s12625  ; renamed address
  call void @sparrow__valkey__close_s3557550934(ptr %t154)
  br label %L199
L205:
  br label %L199
  ; -- END IF
L199:
  ; [sparrow-valkey-pools.adb:60:13]
  ; CALL Give_Back
  ; apply Give_Back (procedure)
  %t155 = load i32, ptr %index_s12624
  %t156 = load i1, ptr @sparrow__valkey__pools__lender__give_back_s2701081346.elab  ; access-before-elaboration flag of Give_Back
  br i1 %t156, label %L207, label %L206, !prof !1
L206:
  br label %L208
L208:
  %t157 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t157)  ; subprogram body not yet elaborated
  unreachable
L207:
  %t158 = load ptr, ptr %this_s12622
  %t159 = icmp eq ptr %t158, null
  br i1 %t159, label %L209, label %L210, !prof !0
L209:
  br label %L158  ; access check (null dereference)
L210:
  %t160 = getelementptr i8, ptr %t158, i64 120  ; field
  %t161 = add i32 2, 0  ; static level of the master in hand
  %t162 = getelementptr i8, ptr %t160, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t161, ptr %t162 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %t160)
  %t163 = call ptr @__ada_master_current()
  store ptr %t163, ptr %t164
  br label %L212
L214:
  %t165 = load ptr, ptr %t164
  call void @__ada_master_unwind(ptr %t165)
  br label %L213
L212:
  invoke void @sparrow__valkey__pools__lender__give_back_s2701081346(ptr %t160, i32 %t155)
          to label %L216 unwind label %L215
L216:
  call void @__ada_prot_service(ptr %t160)
  br label %L211
L215:
  %t166 = landingpad { ptr, i32 }
          cleanup
  br label %L214
L213:
  call void @__ada_prot_service(ptr %t160)
  call void @__ada_reraise()
  unreachable
L211:
  ; [sparrow-valkey-pools.adb:61:13]
  call void @__ada_reraise_occurrence(ptr %t141)  ; the occurrence its handler handles
  unreachable
L197:
  call void @__ada_reraise()
  unreachable
L169:
  ; [sparrow-valkey-pools.adb:63:7]
  ; CALL Give_Back
  ; apply Give_Back (procedure)
  %t167 = load i32, ptr %index_s12624
  %t168 = load i1, ptr @sparrow__valkey__pools__lender__give_back_s2701081346.elab  ; access-before-elaboration flag of Give_Back
  br i1 %t168, label %L218, label %L217, !prof !1
L217:
  br label %L208  ; subprogram body not yet elaborated
L218:
  %t169 = load ptr, ptr %this_s12622
  %t170 = icmp eq ptr %t169, null
  br i1 %t170, label %L219, label %L220, !prof !0
L219:
  br label %L158  ; access check (null dereference)
L220:
  %t171 = getelementptr i8, ptr %t169, i64 120  ; field
  %t172 = add i32 1, 0  ; static level of the master in hand
  %t173 = getelementptr i8, ptr %t171, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t172, ptr %t173 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %t171)
  %t174 = call ptr @__ada_master_current()
  store ptr %t174, ptr %t175
  br label %L222
L224:
  %t176 = load ptr, ptr %t175
  call void @__ada_master_unwind(ptr %t176)
  br label %L223
L222:
  invoke void @sparrow__valkey__pools__lender__give_back_s2701081346(ptr %t171, i32 %t167)
          to label %L226 unwind label %L225
L226:
  call void @__ada_prot_service(ptr %t171)
  br label %L221
L225:
  %t177 = landingpad { ptr, i32 }
          cleanup
  br label %L224
L223:
  call void @__ada_prot_service(ptr %t171)
  call void @__ada_reraise()
  unreachable
L221:
  ret void
}


; ============================================================
; PROCEDURE Read_Replies
  ; [sparrow-valkey-pools.adb:66:4]
; ============================================================
define void @sparrow__valkey__pools__read_replies_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %answer_s12628 = alloca [22 x i8], align 8  ; record type
  %refused_s12629 = alloca [24 x i8], align 8  ; record type
  %t70 = alloca i32  ; finalization cursor
  %t72 = alloca ptr
  %ss.mark.75 = alloca { ptr, i64, i64 }
  %ss.mark.83 = alloca { ptr, i64, i64 }
  %t87 = alloca i32  ; finalization cursor
  %t89 = alloca ptr
  %t106 = alloca i32  ; finalization cursor
  %t108 = alloca ptr
  %t115 = alloca ptr  ; anonymous object
  store ptr null, ptr %t115
  %t118 = alloca ptr
  %t130 = alloca ptr
  %t144 = alloca ptr
  %t176 = alloca ptr
  %t186 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L228, label %L227, !prof !1  ; stack extent probe
L227:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L228
L228:
  %link_s12627 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L229
L231:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L230
L229:
  ; [sparrow-valkey-pools.adb:67:7]
  ; VAR Answer : ptr
  %t11 = getelementptr i8, ptr %answer_s12628, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 22, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %answer_s12628, i64 0
  %t14 = getelementptr i8, ptr %t12, i64 0  ; Kind default
  store i8 4, ptr %t14
  %t15 = getelementptr i8, ptr %t12, i64 1  ; Item
  %t17 = getelementptr i8, ptr %t15, i64 0  ; Kind default
  store i8 6, ptr %t17
  %t18 = add i32 0, 0
  %t19 = getelementptr i8, ptr %t15, i64 9  ; Number default
  %t20 = sext i32 %t18 to i64
  store i64 %t20, ptr %t19
  %t21 = add i32 0, 1
  %t24 = icmp sge i32 %t21, 1
  %t25 = icmp sle i32 %t21, 2147483647
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L234, label %L233, !prof !1
L233:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  %t28 = inttoptr i64 %t27 to ptr
  store ptr %t28, ptr @__current_exception  ; bound check
  %t29 = load ptr, ptr @__pending_detail
  store ptr %t29, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L231
L234:
  %t30 = getelementptr i8, ptr %t15, i64 17  ; Next default
  store i32 %t21, ptr %t30
  %t31 = getelementptr i8, ptr %t15, i64 1  ; Text
  %t32 = add i32 0, 1
  %t35 = icmp sge i32 %t32, 1
  %t36 = icmp sle i32 %t32, 2147483647
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L236, label %L235, !prof !1
L235:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  %t39 = inttoptr i64 %t38 to ptr
  store ptr %t39, ptr @__current_exception  ; bound check
  %t40 = load ptr, ptr @__pending_detail
  store ptr %t40, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L231
L236:
  %t41 = getelementptr i8, ptr %t31, i64 0  ; First default
  store i32 %t32, ptr %t41
  %t42 = add i32 0, 0
  %t45 = icmp sge i32 %t42, 0
  %t46 = icmp sle i32 %t42, 2147483647
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L238, label %L237, !prof !1
L237:
  %t48 = ptrtoint ptr @__exc.constraint_error to i64
  %t49 = inttoptr i64 %t48 to ptr
  store ptr %t49, ptr @__current_exception  ; bound check
  %t50 = load ptr, ptr @__pending_detail
  store ptr %t50, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L231
L238:
  %t51 = getelementptr i8, ptr %t31, i64 4  ; Last default
  store i32 %t42, ptr %t51
  ; [sparrow-valkey-pools.adb:68:7]
  ; VAR Refused : ptr
  %t52 = getelementptr i8, ptr %refused_s12629, i64 0
  call void @llvm.memset.p0.i64(ptr %t52, i8 0, i64 24, i1 false)  ; cleared
  %t53 = getelementptr i8, ptr %refused_s12629, i64 0
  %t54 = inttoptr i64 0 to ptr
  %t55 = getelementptr i8, ptr %t53, i64 4  ; Data default
  %t57 = icmp eq ptr %t54, null
  br i1 %t57, label %L240, label %L239
L239:
  %t58 = load {ptr, ptr}, ptr %t54
  br label %L241
L240:
  br label %L241
L241:
  %t56 = phi {ptr, ptr} [ %t58, %L239 ], [ zeroinitializer, %L240 ]
  store {ptr, ptr} %t56, ptr %t55
  %t59 = add i32 0, 0
  %t62 = icmp sge i32 %t59, 0
  %t63 = icmp sle i32 %t59, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L243, label %L242, !prof !1
L242:
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  %t66 = inttoptr i64 %t65 to ptr
  store ptr %t66, ptr @__current_exception  ; bound check
  %t67 = load ptr, ptr @__pending_detail
  store ptr %t67, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L231
L243:
  %t68 = getelementptr i8, ptr %t53, i64 20  ; Last default
  store i32 %t59, ptr %t68
  invoke void @sparrow__strings__str_unbound.initialize(ptr %refused_s12629)
          to label %L244 unwind label %L232
L244:
  store i32 1, ptr %t7
  store i32 0, ptr %t70
  %t71 = call ptr @__ada_master_current()
  store ptr %t71, ptr %t72
  br label %L245
L247:
  %t73 = load ptr, ptr %t72
  call void @__ada_master_unwind(ptr %t73)
  br label %L246
L245:
  ; [sparrow-valkey-pools.adb:70:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L249
  ; -- loop header (L249)
L249:
  %ss.mark.entry.76 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.76, ptr %ss.mark.75
  ; -- WHILE condition
  ; apply Replies_Due (function)
  %t78 = invoke i32 @sparrow__valkey__replies_due_s4181397617(ptr %link_s12627)
          to label %L252 unwind label %L248
L252:
  %t79 = add i32 0, 0
  %t80 = icmp sgt i32 %t78, %t79
  %t81 = zext i1 %t80 to i8
  %t82 = icmp ne i8 %t81, 0
  br i1 %t82, label %L250, label %L251  ; WHILE cond -> body/exit
  ; -- loop body (L250)
L250:
  %ss.mark.entry.84 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.84, ptr %ss.mark.83
  ; [sparrow-valkey-pools.adb:71:10]
  ; CALL Read_Reply
  ; apply Read_Reply (procedure)
  invoke void @sparrow__valkey__read_reply_s3166641221(ptr %link_s12627, ptr %answer_s12628)
          to label %L253 unwind label %L248
L253:
  store i32 0, ptr %t87
  %t88 = call ptr @__ada_master_current()
  store ptr %t88, ptr %t89
  br label %L254
L256:
  %t90 = load ptr, ptr %t89
  call void @__ada_master_unwind(ptr %t90)
  br label %L255
L254:
  ; [sparrow-valkey-pools.adb:72:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Kind (function)
  %t92 = invoke i8 @sparrow__valkey__kind_s3476721760(ptr %answer_s12628)
          to label %L259 unwind label %L257
L259:
  %t94 = icmp eq i8 %t92, 1
  %t95 = zext i1 %t94 to i8
  %t96 = icmp ne i8 %t95, 0
  br label %Landthen_check262
Landthen_check262:
  br i1 %t96, label %Landthen_right260, label %Landthen_done261
Landthen_right260:
  ; apply Length (function)
  %t98 = invoke i32 @sparrow__strings__length_s4131204560(ptr %refused_s12629)
          to label %L263 unwind label %L257
L263:
  %t99 = add i32 0, 0
  %t100 = icmp eq i32 %t98, %t99
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br label %Landthen_merge264
Landthen_merge264:
  br label %Landthen_done261
Landthen_done261:
  %t103 = phi i1 [ false, %Landthen_check262 ], [ %t102, %Landthen_merge264 ]
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br i1 %t105, label %L265, label %L266  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L265:
  store i32 0, ptr %t106
  %t107 = call ptr @__ada_master_current()
  store ptr %t107, ptr %t108
  br label %L267
L269:
  %t109 = load ptr, ptr %t108
  call void @__ada_master_unwind(ptr %t109)
  br label %L268
L267:
  ; [sparrow-valkey-pools.adb:73:13]
  ; ASSIGN Refused :=
  ; apply To_Str_Unbound (function)
  ; apply Text (function)
  %t113 = invoke {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr %link_s12627, ptr %answer_s12628)
          to label %L271 unwind label %L270
L271:
  %t114 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t113)
          to label %L272 unwind label %L270
L272:
  store ptr %t114, ptr %t115
  store i32 1, ptr %t106
  %t117 = call ptr @__ada_master_current()
  store ptr %t117, ptr %t118
  br label %L273
L275:
  %t119 = load ptr, ptr %t118
  call void @__ada_master_unwind(ptr %t119)
  br label %L274
L273:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %refused_s12629)
          to label %L277 unwind label %L276
L277:
  call void @llvm.memcpy.p0.p0.i64(ptr %refused_s12629, ptr %t114, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %refused_s12629)
          to label %L278 unwind label %L276
L278:
  br label %L279
L276:
  %t120 = landingpad { ptr, i32 }
          cleanup
  br label %L275
L274:
  store i8 1, ptr @__finalize_failed
  br label %L279
L279:
  %t121 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t122 = icmp ne i8 %t121, 0
  br i1 %t122, label %L280, label %L281, !prof !0
L280:
  %t123 = ptrtoint ptr @__exc.program_error to i64
  %t124 = inttoptr i64 %t123 to ptr
  store ptr %t124, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t125 = load ptr, ptr @__pending_detail
  store ptr %t125, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L269
L281:
  br label %L282
L270:
  %t126 = landingpad { ptr, i32 }
          cleanup
  br label %L269
L268:
  %t127 = call i64 @__ada_current_exception()
  %t128 = load ptr, ptr @__reported_detail
  %t129 = call ptr @__ada_master_current()
  store ptr %t129, ptr %t130
  br label %L283
L285:
  %t131 = load ptr, ptr %t130
  call void @__ada_master_unwind(ptr %t131)
  br label %L284
L283:
  br label %L287
L287:
  %t132 = load i32, ptr %t106
  switch i32 %t132, label %L288 [ i32 1, label %L289 ]
L289:
  store i32 0, ptr %t106
  %t133 = load ptr, ptr %t115
  %t134 = icmp ne ptr %t133, null
  br i1 %t134, label %L290, label %L287
L290:
  store ptr null, ptr %t115
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t133)
          to label %L291 unwind label %L286
L291:
  br label %L287
L286:
  %t135 = landingpad { ptr, i32 }
          cleanup
  br label %L285
L284:
  store i8 1, ptr @__finalize_failed
  br label %L287
L288:
  %t136 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t137 = icmp ne i8 %t136, 0
  br i1 %t137, label %L292, label %L293, !prof !0
L292:
  %t138 = ptrtoint ptr @__exc.program_error to i64
  %t139 = inttoptr i64 %t138 to ptr
  store ptr %t139, ptr @__current_exception  ; a Finalize propagated an exception
  %t140 = load ptr, ptr @__pending_detail
  store ptr %t140, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L256
L293:
  store ptr %t128, ptr @__pending_detail  ; its message goes on too
  %t141 = inttoptr i64 %t127 to ptr
  store ptr %t141, ptr @__current_exception  ; propagates after finalization
  %t142 = load ptr, ptr @__pending_detail
  store ptr %t142, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L256
L282:
  %t143 = call ptr @__ada_master_current()
  store ptr %t143, ptr %t144
  br label %L294
L296:
  %t145 = load ptr, ptr %t144
  call void @__ada_master_unwind(ptr %t145)
  br label %L295
L294:
  br label %L298
L298:
  %t146 = load i32, ptr %t106
  switch i32 %t146, label %L299 [ i32 1, label %L300 ]
L300:
  store i32 0, ptr %t106
  %t147 = load ptr, ptr %t115
  %t148 = icmp ne ptr %t147, null
  br i1 %t148, label %L301, label %L298
L301:
  store ptr null, ptr %t115
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t147)
          to label %L302 unwind label %L297
L302:
  br label %L298
L297:
  %t149 = landingpad { ptr, i32 }
          cleanup
  br label %L296
L295:
  store i8 1, ptr @__finalize_failed
  br label %L298
L299:
  %t150 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t151 = icmp ne i8 %t150, 0
  br i1 %t151, label %L303, label %L304, !prof !0
L303:
  %t152 = ptrtoint ptr @__exc.program_error to i64
  %t153 = inttoptr i64 %t152 to ptr
  store ptr %t153, ptr @__current_exception  ; a Finalize propagated an exception
  %t154 = load ptr, ptr @__pending_detail
  store ptr %t154, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L256
L304:
  br label %L258
L266:
  br label %L258
  ; -- END IF
L258:
  br label %L305
L257:
  %t155 = landingpad { ptr, i32 }
          cleanup
  br label %L256
L255:
  br label %L247  ; reraise into the enclosing frame
L305:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.83
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.157 = load { ptr, i64, i64 }, ptr %ss.mark.75
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.157)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L249
  ; -- END LOOP (L251)
L251:
  %ss.mark.held.158 = load { ptr, i64, i64 }, ptr %ss.mark.75
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.158)  ; secondary stack master left
  br label %L306
L248:
  %t159 = landingpad { ptr, i32 }
          cleanup
  br label %L247
L246:
  br label %L231  ; reraise into the enclosing frame
L306:
  ; [sparrow-valkey-pools.adb:76:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t161 = invoke i32 @sparrow__strings__length_s4131204560(ptr %refused_s12629)
          to label %L308 unwind label %L232
L308:
  %t162 = add i32 0, 0
  %t163 = icmp sgt i32 %t161, %t162
  %t164 = zext i1 %t163 to i8
  %t165 = icmp ne i8 %t164, 0
  br i1 %t165, label %L309, label %L310  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L309:
  ; [sparrow-valkey-pools.adb:77:10]
  ; RAISE sparrow__valkey__command_error
  ; apply To_String (function)
  ; apply To_Str (function)
  %t167 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %refused_s12629)
          to label %L311 unwind label %L232
L311:
  %t168 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t167)
          to label %L312 unwind label %L232
L312:
  call void @__ada_pend_message({ptr, ptr} %t168)
  %t169 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  %t170 = inttoptr i64 %t169 to ptr
  store ptr %t170, ptr @__current_exception  ; raise statement
  %t171 = load ptr, ptr @__pending_detail
  store ptr %t171, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L231
L310:
  br label %L307
  ; -- END IF
L307:
  br label %L313
L232:
  %t172 = landingpad { ptr, i32 }
          cleanup
  br label %L231
L230:
  %t173 = call i64 @__ada_current_exception()
  %t174 = load ptr, ptr @__reported_detail
  %t175 = call ptr @__ada_master_current()
  store ptr %t175, ptr %t176
  br label %L314
L316:
  %t177 = load ptr, ptr %t176
  call void @__ada_master_unwind(ptr %t177)
  br label %L315
L314:
  br label %L318
L318:
  %t178 = load i32, ptr %t7
  switch i32 %t178, label %L319 [ i32 1, label %L320 ]
L320:
  store i32 0, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %refused_s12629)
          to label %L321 unwind label %L317
L321:
  br label %L318
L317:
  %t181 = landingpad { ptr, i32 }
          cleanup
  br label %L316
L315:
  store i8 1, ptr @__finalize_failed
  br label %L318
L319:
  %t182 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t183 = icmp ne i8 %t182, 0
  br i1 %t183, label %L322, label %L323, !prof !0
L322:
  br label %L324
L324:
  %t184 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t184)  ; a Finalize propagated an exception
  unreachable
L323:
  store ptr %t174, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t173)  ; propagates after finalization
  unreachable
L313:
  %t185 = call ptr @__ada_master_current()
  store ptr %t185, ptr %t186
  br label %L325
L327:
  %t187 = load ptr, ptr %t186
  call void @__ada_master_unwind(ptr %t187)
  br label %L326
L325:
  br label %L329
L329:
  %t188 = load i32, ptr %t7
  switch i32 %t188, label %L330 [ i32 1, label %L331 ]
L331:
  store i32 0, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %refused_s12629)
          to label %L332 unwind label %L328
L332:
  br label %L329
L328:
  %t191 = landingpad { ptr, i32 }
          cleanup
  br label %L327
L326:
  store i8 1, ptr @__finalize_failed
  br label %L329
L330:
  %t192 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t193 = icmp ne i8 %t192, 0
  br i1 %t193, label %L333, label %L334, !prof !0
L333:
  br label %L324  ; a Finalize propagated an exception
L334:
  %ss.mark.held.194 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.194)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__valkey__pools___elab() {
entry:
  %t8 = icmp sge i32 1, 1
  %t9 = icmp sle i32 1, 2147483647
  %t10 = and i1 %t8, %t9
  br i1 %t10, label %L338, label %L337, !prof !1
L337:
  br label %L339
L339:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; bound check
  unreachable
L338:
  store i1 true, ptr @sparrow__valkey__pools__lender__give_back_s2701081346.elab  ; Give_Back body elaborated
  store i1 true, ptr @sparrow__valkey__pools__new_pool_s3074614369.elab  ; New_Pool body elaborated
  store i1 true, ptr @sparrow__valkey__pools__with_connection_s2525652881.elab  ; With_Connection body elaborated
  store i1 true, ptr @sparrow__valkey__pools__read_replies_s3557550934.elab  ; Read_Replies body elaborated
  store i1 true, ptr @sparrow__valkey__pools.elab  ; Pools body elaborated
  ret void
}


; String constants
@sparrow__valkey__pools.elab = linkonce_odr global i1 false
@sparrow__valkey__pools__new_pool_s3074614369.elab = linkonce_odr global i1 false
@sparrow__valkey__pools__with_connection_s2525652881.elab = linkonce_odr global i1 false
@sparrow__valkey__pools__read_replies_s3557550934.elab = linkonce_odr global i1 false
@__prot.sparrow__valkey__pools__lender.entries = internal constant [1 x { ptr, ptr }] [{ ptr, ptr } { ptr @sparrow__valkey__pools__lender__borrow_s12613.bar, ptr @sparrow__valkey__pools__lender__borrow_s12613.ent }]
@sparrow__valkey__pools__lender__give_back_s2701081346.elab = linkonce_odr global i1 false
@__rt_cbnd_1 = internal global i64 zeroinitializer
@__ada_pool.sparrow__valkey__pools__pool_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__valkey__pools__pool_access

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
  br i1 %stack.fits, label %L763, label %L762, !prof !1  ; stack extent probe
L762:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L763
L763:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L765, label %L764, !prof !1
L764:
  br label %L766
L766:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L765:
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
; External Ada subprogram declarations

  ; [sparrow-valkey_protocol.ads:11:4]
  ; CONST Max_Elements : i32
  ; [sparrow-valkey_protocol.ads:12:4]
  ; CONST Max_Bulk_Length : i32
  ; [sparrow-valkey_protocol.adb:5:4]
  ; CONST CRLF : {ptr, ptr}
@sparrow__valkey_protocol__crlf.data = linkonce_odr global [2 x i8] zeroinitializer
@sparrow__valkey_protocol__crlf.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 2 }
@sparrow__valkey_protocol__crlf = linkonce_odr constant {ptr, ptr} { ptr @sparrow__valkey_protocol__crlf.data, ptr @sparrow__valkey_protocol__crlf.bounds }

; ============================================================
; FUNCTION Line_End
  ; [sparrow-valkey_protocol.adb:8:4]
; ============================================================
define linkonce_odr i32 @sparrow__valkey_protocol__line_end_s2920819091({ptr, ptr} %p0, i32 %p1) {
entry:
  %data_s12140 = alloca {ptr, ptr}
  %from_s12141 = alloca i32
  %index_s12142 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %data_s12140
  store i32 %p1, ptr %from_s12141
  ; [sparrow-valkey_protocol.adb:10:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %from_s12141, !range !7
  %t7 = load {ptr, ptr}, ptr %data_s12140
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t11 = icmp sgt i32 %t5, %a1.last
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L916, label %L917  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L916:
  ; [sparrow-valkey_protocol.adb:11:10]
  ; RETURN from Line_End
  %t14 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t14
L917:
  br label %L915
  ; -- END IF
L915:
  ; [sparrow-valkey_protocol.adb:13:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t15 = load i32, ptr %from_s12141, !range !7
  %t17 = load {ptr, ptr}, ptr %data_s12140
  %a.bounds.18 = extractvalue {ptr, ptr} %t17, 1
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.20 = load i32, ptr %a1.last.addr.19
  %t21 = add i32 0, 1
  %t23 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.20, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L918, label %L919, !prof !0
L918:
  br label %L920
L920:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; arithmetic overflow
  unreachable
L919:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t15, %t24
  br i1 %Index.range.null, label %L924, label %L921, !prof !5  ; -> loop.exit / loop.init
L921:
  store i32 %t15, ptr %index_s12142
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L922
L922:
  %t29 = load i32, ptr %index_s12142
  ; [sparrow-valkey_protocol.adb:14:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t30 = load {ptr, ptr}, ptr %data_s12140
  %a.data = extractvalue {ptr, ptr} %t30, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t37 = load i32, ptr %index_s12142, !range !7
  %a.last = sext i32 %t37 to i64
  %t39 = sext i32 %a1.first to i64
  %t40 = sext i32 %a1.last.36 to i64
  %index.offset = sub i64 %a.last, %t39  ; index - first
  %t42 = sub i64 %t40, %t39
  %t43 = add i64 %t42, 1
  %t44 = icmp slt i64 %t43, 1
  %index.room = select i1 %t44, i64 0, i64 %t43  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L926, label %L927, !prof !0
L926:
  br label %L920  ; index check failed
L927:
  %t47 = sext i32 %t37 to i64
  %t48 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t47, %t48  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t53 = icmp eq i8 %a.elt, 13
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br label %Landthen_check930
Landthen_check930:
  br i1 %t55, label %Landthen_right928, label %Landthen_done929
Landthen_right928:
  ; apply Data (symbol)
  %t56 = load {ptr, ptr}, ptr %data_s12140
  %a.data.57 = extractvalue {ptr, ptr} %t56, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = load i32, ptr %index_s12142, !range !7
  %t64 = add i32 0, 1
  %t66 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t63, i32 %t64)
  %t67 = extractvalue {i32, i1} %t66, 0
  %t68 = extractvalue {i32, i1} %t66, 1
  br i1 %t68, label %L931, label %L932, !prof !0
L931:
  br label %L920  ; arithmetic overflow
L932:
  %a.last.69 = sext i32 %t67 to i64
  %t70 = sext i32 %a1.first.60 to i64
  %t71 = sext i32 %a1.last.62 to i64
  %index.offset.72 = sub i64 %a.last.69, %t70  ; index - first
  %t73 = sub i64 %t71, %t70
  %t74 = add i64 %t73, 1
  %t75 = icmp slt i64 %t74, 1
  %index.room.76 = select i1 %t75, i64 0, i64 %t74  ; the elements
  %index.outside.77 = icmp uge i64 %index.offset.72, %index.room.76
  br i1 %index.outside.77, label %L933, label %L934, !prof !0
L933:
  br label %L920  ; index check failed
L934:
  %t78 = sext i32 %t67 to i64
  %t79 = sext i32 %a1.first.60 to i64
  %elt.offset.80 = sub nsw i64 %t78, %t79  ; index - A'FIRST
  %a.elt.addr.81 = getelementptr inbounds i8, ptr %a.data.57, i64 %elt.offset.80  ; &A (I)
  %a.elt.82 = load i8, ptr %a.elt.addr.81  ; A (I)
  %t84 = icmp eq i8 %a.elt.82, 10
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br label %Landthen_merge935
Landthen_merge935:
  br label %Landthen_done929
Landthen_done929:
  %t87 = phi i1 [ false, %Landthen_check930 ], [ %t86, %Landthen_merge935 ]
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L936, label %L937  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L936:
  ; [sparrow-valkey_protocol.adb:15:13]
  ; RETURN from Line_End
  %t90 = load i32, ptr %index_s12142, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t90
L937:
  br label %L925
  ; -- END IF
L925:
  br label %L923
L923:
  %Index.at.last = icmp eq i32 %t29, %t24
  br i1 %Index.at.last, label %L924, label %L938  ; -> loop.exit / loop.inc
L938:
  %t92 = add nsw i32 %t29, 1
  store i32 %t92, ptr %index_s12142
  br label %L922
L924:
  ; [sparrow-valkey_protocol.adb:18:7]
  ; RETURN from Line_End
  %t93 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t93
}


; ============================================================
; FUNCTION Number_Of
  ; [sparrow-valkey_protocol.adb:29:4]
; ============================================================
define linkonce_odr ptr @sparrow__valkey_protocol__number_of_s2387233244({ptr, ptr} %p0) {
entry:
  %text_s12146 = alloca {ptr, ptr}
  %negative_s12147 = alloca i8, align 4
  %first_s12148 = alloca i32
  %value_s12149 = alloca i64
  %index_s12150 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %text_s12146
  ; [sparrow-valkey_protocol.adb:31:7]
  ; CONST Negative : i8
  %t6 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t12 = sext i32 %a1.first to i64
  %t13 = sext i32 %a1.last to i64
  %t14 = sub i64 %t13, %t12
  %t15 = add i64 %t14, 1
  %t16 = icmp sgt i64 %t12, %t13
  %t17 = select i1 %t16, i64 0, i64 %t15
  %t18 = add i32 0, 0
  %t20 = sext i32 %t18 to i64
  %t19 = icmp sgt i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check943
Landthen_check943:
  br i1 %t22, label %Landthen_right941, label %Landthen_done942
Landthen_right941:
  ; apply Text (symbol)
  %t23 = load {ptr, ptr}, ptr %text_s12146
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t31 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.32 = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a.last = sext i32 %a1.first.34 to i64
  %t36 = sext i32 %a1.first.27 to i64
  %t37 = sext i32 %a1.last.29 to i64
  %index.offset = sub i64 %a.last, %t36  ; index - first
  %t39 = sub i64 %t37, %t36
  %t40 = add i64 %t39, 1
  %t41 = icmp slt i64 %t40, 1
  %index.room = select i1 %t41, i64 0, i64 %t40  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L944, label %L945, !prof !0
L944:
  br label %L946
L946:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; index check failed
  unreachable
L945:
  %t45 = sext i32 %a1.first.34 to i64
  %t46 = sext i32 %a1.first.27 to i64
  %elt.offset = sub nsw i64 %t45, %t46  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t50 = add i8 0, 45
  %t51 = icmp eq i8 %a.elt, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_merge947
Landthen_merge947:
  br label %Landthen_done942
Landthen_done942:
  %t54 = phi i1 [ false, %Landthen_check943 ], [ %t53, %Landthen_merge947 ]
  %t55 = zext i1 %t54 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t55, ptr %negative_s12147
  ; [sparrow-valkey_protocol.adb:32:7]
  ; CONST First : i32
  ; [sparrow-valkey_protocol.adb:32:39]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t56 = load i8, ptr %negative_s12147, !range !8
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L949, label %L950  ; IF expression condition
L949:
  %t59 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.60 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %t63 = add i32 0, 1
  %t65 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.62, i32 %t63)
  %t66 = extractvalue {i32, i1} %t65, 0
  %t67 = extractvalue {i32, i1} %t65, 1
  br i1 %t67, label %L951, label %L952, !prof !0
L951:
  br label %L946  ; arithmetic overflow
L952:
  br label %L953
L953:
  br label %L948
L950:
  %t69 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.70 = extractvalue {ptr, ptr} %t69, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  br label %L954
L954:
  br label %L948
L948:
  %t73 = phi i32 [ %t66, %L953 ], [ %a1.first.72, %L954 ]
  store i32 %t73, ptr %first_s12148
  ; [sparrow-valkey_protocol.adb:33:7]
  ; VAR Value : i64
  %t74 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t75 = sext i32 %t74 to i64
  store i64 %t75, ptr %value_s12149
  ; [sparrow-valkey_protocol.adb:35:7]
  ; IF statement
  ; -- evaluate condition
  %t77 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.78 = extractvalue {ptr, ptr} %t77, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t83 = sext i32 %a1.first.80 to i64
  %t84 = sext i32 %a1.last.82 to i64
  %t85 = sub i64 %t84, %t83
  %t86 = add i64 %t85, 1
  %t87 = icmp sgt i64 %t83, %t84
  %t88 = select i1 %t87, i64 0, i64 %t86
  %t89 = add i32 0, 0
  %t91 = sext i32 %t89 to i64
  %t90 = icmp eq i64 %t88, %t91
  %t92 = zext i1 %t90 to i8
  %t93 = icmp ne i8 %t92, 0
  br label %Lorelse_check958
Lorelse_check958:
  br i1 %t93, label %Lorelse_done957, label %Lorelse_right956
Lorelse_right956:
  %t94 = load i32, ptr %first_s12148, !range !10
  %t96 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.97 = extractvalue {ptr, ptr} %t96, 1
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = icmp sgt i32 %t94, %a1.last.99
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br label %Lorelse_merge959
Lorelse_merge959:
  br label %Lorelse_done957
Lorelse_done957:
  %t103 = phi i1 [ true, %Lorelse_check958 ], [ %t102, %Lorelse_merge959 ]
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Lorelse_check962
Lorelse_check962:
  br i1 %t105, label %Lorelse_done961, label %Lorelse_right960
Lorelse_right960:
  %t107 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.108 = extractvalue {ptr, ptr} %t107, 1
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.110 = load i32, ptr %a1.last.addr.109
  %t111 = load i32, ptr %first_s12148, !range !10
  %t113 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.110, i32 %t111)
  %t114 = extractvalue {i32, i1} %t113, 0
  %t115 = extractvalue {i32, i1} %t113, 1
  br i1 %t115, label %L963, label %L964, !prof !0
L963:
  br label %L946  ; arithmetic overflow
L964:
  %t116 = add i32 0, 1
  %t118 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t114, i32 %t116)
  %t119 = extractvalue {i32, i1} %t118, 0
  %t120 = extractvalue {i32, i1} %t118, 1
  br i1 %t120, label %L965, label %L966, !prof !0
L965:
  br label %L946  ; arithmetic overflow
L966:
  %t121 = add i32 0, 18
  %t122 = icmp sgt i32 %t119, %t121
  %t123 = zext i1 %t122 to i8
  %t124 = icmp ne i8 %t123, 0
  br label %Lorelse_merge967
Lorelse_merge967:
  br label %Lorelse_done961
Lorelse_done961:
  %t125 = phi i1 [ true, %Lorelse_check962 ], [ %t124, %Lorelse_merge967 ]
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br i1 %t127, label %L968, label %L969  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L968:
  ; [sparrow-valkey_protocol.adb:36:10]
  ; RETURN from Number_Of
  %t128 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t129 = getelementptr i8, ptr %t128, i64 0  ; field
  store i8 0, ptr %t129
  ret ptr %t128
L969:
  br label %L955
  ; -- END IF
L955:
  ; [sparrow-valkey_protocol.adb:38:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t131 = load i32, ptr %first_s12148, !range !10
  %t133 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.134 = extractvalue {ptr, ptr} %t133, 1
  %a1.last.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.136 = load i32, ptr %a1.last.addr.135
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t131, %a1.last.136
  br i1 %Index.range.null, label %L973, label %L970, !prof !5  ; -> loop.exit / loop.init
L970:
  store i32 %t131, ptr %index_s12150
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L971
L971:
  %t139 = load i32, ptr %index_s12150
  ; [sparrow-valkey_protocol.adb:39:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t140 = load {ptr, ptr}, ptr %text_s12146
  %a.data.141 = extractvalue {ptr, ptr} %t140, 0
  %a.bounds.142 = extractvalue {ptr, ptr} %t140, 1
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.144 = load i32, ptr %a1.first.addr.143
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %t147 = load i32, ptr %index_s12150, !range !10
  %a.last.148 = sext i32 %t147 to i64
  %t149 = sext i32 %a1.first.144 to i64
  %t150 = sext i32 %a1.last.146 to i64
  %index.offset.151 = sub i64 %a.last.148, %t149  ; index - first
  %t152 = sub i64 %t150, %t149
  %t153 = add i64 %t152, 1
  %t154 = icmp slt i64 %t153, 1
  %index.room.155 = select i1 %t154, i64 0, i64 %t153  ; the elements
  %index.outside.156 = icmp uge i64 %index.offset.151, %index.room.155
  br i1 %index.outside.156, label %L975, label %L976, !prof !0
L975:
  br label %L946  ; index check failed
L976:
  %t157 = sext i32 %t147 to i64
  %t158 = sext i32 %a1.first.144 to i64
  %elt.offset.159 = sub nsw i64 %t157, %t158  ; index - A'FIRST
  %a.elt.addr.160 = getelementptr inbounds i8, ptr %a.data.141, i64 %elt.offset.159  ; &A (I)
  %a.elt.161 = load i8, ptr %a.elt.addr.160  ; A (I)
  %t162 = add i8 0, 48
  %t163 = add i8 0, 57
  %t164 = zext i8 %a.elt.161 to i32
  %t165 = zext i8 %t162 to i32
  %t166 = zext i8 %t163 to i32
  %t167 = icmp sge i32 %t164, %t165
  %t168 = icmp sle i32 %t164, %t166
  %t169 = and i1 %t167, %t168
  %t170 = xor i1 %t169, 1
  %t171 = zext i1 %t170 to i8
  %t172 = icmp ne i8 %t171, 0
  br label %Lorelse_check979
Lorelse_check979:
  br i1 %t172, label %Lorelse_done978, label %Lorelse_right977
Lorelse_right977:
  %t173 = load i64, ptr %value_s12149
  %t174 = add i64 0, 9223372036854775807  ; Last'LAST
  %t175 = add i32 0, 9
  %t177 = sext i32 %t175 to i64
  %t178 = sub nsw i64 %t174, %t177  ; wrapping here is erroneous or impossible
  %t179 = add i32 0, 10
  %t181 = sext i32 %t179 to i64
  %t180 = udiv i64 %t178, %t181
  %t182 = icmp sgt i64 %t173, %t180
  %t183 = zext i1 %t182 to i8
  %t184 = icmp ne i8 %t183, 0
  br label %Lorelse_merge980
Lorelse_merge980:
  br label %Lorelse_done978
Lorelse_done978:
  %t185 = phi i1 [ true, %Lorelse_check979 ], [ %t184, %Lorelse_merge980 ]
  %t186 = zext i1 %t185 to i8
  %t187 = icmp ne i8 %t186, 0
  br i1 %t187, label %L981, label %L982  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L981:
  ; [sparrow-valkey_protocol.adb:40:13]
  ; RETURN from Number_Of
  %t188 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t189 = getelementptr i8, ptr %t188, i64 0  ; field
  store i8 0, ptr %t189
  ret ptr %t188
L982:
  br label %L974
  ; -- END IF
L974:
  ; [sparrow-valkey_protocol.adb:42:10]
  ; ASSIGN Value :=
  %t191 = load i64, ptr %value_s12149
  %t192 = add i32 0, 10
  %t194 = sext i32 %t192 to i64
  %t195 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t191, i64 %t194)
  %t196 = extractvalue {i64, i1} %t195, 0
  %t197 = extractvalue {i64, i1} %t195, 1
  br i1 %t197, label %L983, label %L984, !prof !0
L983:
  br label %L946  ; arithmetic overflow
L984:
  ; apply Long (type conversion)
  ; apply Text (symbol)
  %t199 = load {ptr, ptr}, ptr %text_s12146
  %a.data.200 = extractvalue {ptr, ptr} %t199, 0
  %a.bounds.201 = extractvalue {ptr, ptr} %t199, 1
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.201, i32 0
  %a1.first.203 = load i32, ptr %a1.first.addr.202
  %a1.last.addr.204 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  %a1.last.205 = load i32, ptr %a1.last.addr.204
  %t206 = load i32, ptr %index_s12150, !range !10
  %a.last.207 = sext i32 %t206 to i64
  %t208 = sext i32 %a1.first.203 to i64
  %t209 = sext i32 %a1.last.205 to i64
  %index.offset.210 = sub i64 %a.last.207, %t208  ; index - first
  %t211 = sub i64 %t209, %t208
  %t212 = add i64 %t211, 1
  %t213 = icmp slt i64 %t212, 1
  %index.room.214 = select i1 %t213, i64 0, i64 %t212  ; the elements
  %index.outside.215 = icmp uge i64 %index.offset.210, %index.room.214
  br i1 %index.outside.215, label %L985, label %L986, !prof !0
L985:
  br label %L946  ; index check failed
L986:
  %t216 = sext i32 %t206 to i64
  %t217 = sext i32 %a1.first.203 to i64
  %elt.offset.218 = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr.219 = getelementptr inbounds i8, ptr %a.data.200, i64 %elt.offset.218  ; &A (I)
  %a.elt.220 = load i8, ptr %a.elt.addr.219  ; A (I)
  %t221 = zext i8 %a.elt.220 to i32
  %t223 = add i8 0, 48
  %t224 = zext i8 %t223 to i32
  %t226 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t221, i32 %t224)
  %t227 = extractvalue {i32, i1} %t226, 0
  %t228 = extractvalue {i32, i1} %t226, 1
  br i1 %t228, label %L987, label %L988, !prof !0
L987:
  br label %L946  ; arithmetic overflow
L988:
  %t229 = sext i32 %t227 to i64
  %t231 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t196, i64 %t229)
  %t232 = extractvalue {i64, i1} %t231, 0
  %t233 = extractvalue {i64, i1} %t231, 1
  br i1 %t233, label %L989, label %L990, !prof !0
L989:
  br label %L946  ; arithmetic overflow
L990:
  store i64 %t232, ptr %value_s12149  ; assignment
  br label %L972
L972:
  %Index.at.last = icmp eq i32 %t139, %a1.last.136
  br i1 %Index.at.last, label %L973, label %L991  ; -> loop.exit / loop.inc
L991:
  %t236 = add nsw i32 %t139, 1
  store i32 %t236, ptr %index_s12150
  br label %L971
L973:
  ; [sparrow-valkey_protocol.adb:44:7]
  ; RETURN from Number_Of
  %t237 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t238 = getelementptr i8, ptr %t237, i64 0  ; field
  store i8 1, ptr %t238
  %t240 = getelementptr i8, ptr %t237, i64 1  ; field
  ; [sparrow-valkey_protocol.adb:44:40]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t241 = load i8, ptr %negative_s12147, !range !8
  %t242 = icmp ne i8 %t241, 0
  br i1 %t242, label %L993, label %L994  ; IF expression condition
L993:
  %t243 = load i64, ptr %value_s12149
  %t246 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t243)
  %t247 = extractvalue {i64, i1} %t246, 0
  %t248 = extractvalue {i64, i1} %t246, 1
  br i1 %t248, label %L995, label %L996, !prof !0
L995:
  br label %L946  ; arithmetic overflow
L996:
  br label %L997
L997:
  br label %L992
L994:
  %t249 = load i64, ptr %value_s12149
  br label %L998
L998:
  br label %L992
L992:
  %t250 = phi i64 [ %t247, %L997 ], [ %t249, %L998 ]
  store i64 %t250, ptr %t240
  ret ptr %t237
}


; ============================================================
; FUNCTION Element_At
  ; [sparrow-valkey_protocol.adb:47:4]
; ============================================================
define linkonce_odr i168 @sparrow__valkey_protocol__element_at_s3526941882({ptr, ptr} %p0, i32 %p1) {
entry:
  %data_s12151 = alloca {ptr, ptr}
  %position_s12152 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %malformed_element_s12153 = alloca [21 x i8], align 8  ; record type
  %incomplete_element_s12154 = alloca [21 x i8], align 8  ; record type
  %last_line_s12155 = alloca i32
  %t103 = alloca i1  ; membership choices
  %ss.mark.149 = alloca { ptr, i64, i64 }
  %line_s12156 = alloca [8 x i8], align 8  ; record type
  %next_s12157 = alloca i32
  %t197 = alloca [21 x i8]  ; record aggregate
  %t208 = alloca [21 x i8]  ; record aggregate
  %ss.mark.219 = alloca { ptr, i64, i64 }
  %value_s12158 = alloca [9 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t267 = alloca [21 x i8]  ; record aggregate
  %ss.mark.284 = alloca { ptr, i64, i64 }
  %count_s12159 = alloca [9 x i8], align 8  ; record type
  %a.bounds.slot.315 = alloca [2 x i32]  ; bounds for 1 dims
  %t365 = alloca [21 x i8]  ; record aggregate
  %t417 = alloca [21 x i8]  ; record aggregate
  %text_last_s12160 = alloca i32
  %a.bounds.slot.546 = alloca [2 x i32]  ; bounds for 1 dims
  %t580 = alloca i1  ; whether the elements agree
  %t591 = alloca [21 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %data_s12151
  store i32 %p1, ptr %position_s12152
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey_protocol.adb:48:7]
  ; CONST Malformed_Element : ptr
  %t8 = getelementptr i8, ptr %malformed_element_s12153, i64 0  ; field
  store i8 7, ptr %t8
  %t10 = getelementptr i8, ptr %malformed_element_s12153, i64 1  ; Text
  %t11 = add i32 0, 1
  %t14 = icmp sge i32 %t11, 1
  %t15 = icmp sle i32 %t11, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L1002, label %L1001, !prof !1
L1001:
  br label %L1003
L1003:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L1002:
  %t18 = getelementptr i8, ptr %t10, i64 0  ; First default
  store i32 %t11, ptr %t18
  %t19 = add i32 0, 0
  %t22 = icmp sge i32 %t19, 0
  %t23 = icmp sle i32 %t19, 2147483647
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L1005, label %L1004, !prof !1
L1004:
  br label %L1003  ; bound check
L1005:
  %t25 = getelementptr i8, ptr %t10, i64 4  ; Last default
  store i32 %t19, ptr %t25
  %t26 = getelementptr i8, ptr %malformed_element_s12153, i64 9  ; field
  %t27 = add i64 0, 0
  store i64 %t27, ptr %t26
  %t28 = getelementptr i8, ptr %malformed_element_s12153, i64 17  ; field
  %t29 = add i32 0, 1
  %t32 = icmp sge i32 %t29, 1
  %t33 = icmp sle i32 %t29, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L1007, label %L1006, !prof !1
L1006:
  br label %L1003  ; bound check
L1007:
  store i32 %t29, ptr %t28
  ; [sparrow-valkey_protocol.adb:49:7]
  ; CONST Incomplete_Element : ptr
  %t36 = getelementptr i8, ptr %incomplete_element_s12154, i64 0  ; field
  store i8 6, ptr %t36
  %t38 = getelementptr i8, ptr %incomplete_element_s12154, i64 1  ; Text
  %t39 = add i32 0, 1
  %t42 = icmp sge i32 %t39, 1
  %t43 = icmp sle i32 %t39, 2147483647
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L1009, label %L1008, !prof !1
L1008:
  br label %L1003  ; bound check
L1009:
  %t45 = getelementptr i8, ptr %t38, i64 0  ; First default
  store i32 %t39, ptr %t45
  %t46 = add i32 0, 0
  %t49 = icmp sge i32 %t46, 0
  %t50 = icmp sle i32 %t46, 2147483647
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L1011, label %L1010, !prof !1
L1010:
  br label %L1003  ; bound check
L1011:
  %t52 = getelementptr i8, ptr %t38, i64 4  ; Last default
  store i32 %t46, ptr %t52
  %t53 = getelementptr i8, ptr %incomplete_element_s12154, i64 9  ; field
  %t54 = add i64 0, 0
  store i64 %t54, ptr %t53
  %t55 = getelementptr i8, ptr %incomplete_element_s12154, i64 17  ; field
  %t56 = add i32 0, 1
  %t59 = icmp sge i32 %t56, 1
  %t60 = icmp sle i32 %t56, 2147483647
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L1013, label %L1012, !prof !1
L1012:
  br label %L1003  ; bound check
L1013:
  store i32 %t56, ptr %t55
  ; [sparrow-valkey_protocol.adb:50:7]
  ; CONST Last_Line : i32
  ; [sparrow-valkey_protocol.adb:50:49]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t62 = load i32, ptr %position_s12152, !range !7
  %t64 = load {ptr, ptr}, ptr %data_s12151
  %a.bounds = extractvalue {ptr, ptr} %t64, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t68 = icmp slt i32 %t62, %a1.last
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L1015, label %L1016  ; IF expression condition
L1015:
  ; apply Line_End (function)
  %t71 = load {ptr, ptr}, ptr %data_s12151
  %t72 = load i32, ptr %position_s12152, !range !7
  %t73 = add i32 0, 1
  %t75 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t72, i32 %t73)
  %t76 = extractvalue {i32, i1} %t75, 0
  %t77 = extractvalue {i32, i1} %t75, 1
  br i1 %t77, label %L1017, label %L1018, !prof !0
L1017:
  br label %L1003  ; arithmetic overflow
L1018:
  %t78 = call i32 @sparrow__valkey_protocol__line_end_s2920819091({ptr, ptr} %t71, i32 %t76)
  br label %L1019
L1019:
  br label %L1014
L1016:
  %t79 = add i32 0, 0
  br label %L1020
L1020:
  br label %L1014
L1014:
  %t80 = phi i32 [ %t78, %L1019 ], [ %t79, %L1020 ]
  store i32 %t80, ptr %last_line_s12155
  ; [sparrow-valkey_protocol.adb:52:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t81 = load {ptr, ptr}, ptr %data_s12151
  %a.data = extractvalue {ptr, ptr} %t81, 0
  %a.bounds.83 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = load i32, ptr %position_s12152, !range !7
  %a.last = sext i32 %t88 to i64
  %t90 = sext i32 %a1.first to i64
  %t91 = sext i32 %a1.last.87 to i64
  %index.offset = sub i64 %a.last, %t90  ; index - first
  %t93 = sub i64 %t91, %t90
  %t94 = add i64 %t93, 1
  %t95 = icmp slt i64 %t94, 1
  %index.room = select i1 %t95, i64 0, i64 %t94  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1022, label %L1023, !prof !0
L1022:
  br label %L1003  ; index check failed
L1023:
  %t98 = sext i32 %t88 to i64
  %t99 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t98, %t99  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t103
  %t104 = add i8 0, 43
  %t105 = icmp eq i8 %a.elt, %t104
  %t106 = xor i1 %t105, 1
  %t107 = load i1, ptr %t103
  %t108 = and i1 %t107, %t106
  store i1 %t108, ptr %t103
  %t109 = load i1, ptr %t103
  br i1 %t109, label %L1025, label %L1024  ; try the next choice while none has matched
L1025:
  %t110 = add i8 0, 45
  %t111 = icmp eq i8 %a.elt, %t110
  %t112 = xor i1 %t111, 1
  %t113 = load i1, ptr %t103
  %t114 = and i1 %t113, %t112
  store i1 %t114, ptr %t103
  %t115 = load i1, ptr %t103
  br i1 %t115, label %L1026, label %L1024  ; try the next choice while none has matched
L1026:
  %t116 = add i8 0, 58
  %t117 = icmp eq i8 %a.elt, %t116
  %t118 = xor i1 %t117, 1
  %t119 = load i1, ptr %t103
  %t120 = and i1 %t119, %t118
  store i1 %t120, ptr %t103
  %t121 = load i1, ptr %t103
  br i1 %t121, label %L1027, label %L1024  ; try the next choice while none has matched
L1027:
  %t122 = add i8 0, 36
  %t123 = icmp eq i8 %a.elt, %t122
  %t124 = xor i1 %t123, 1
  %t125 = load i1, ptr %t103
  %t126 = and i1 %t125, %t124
  store i1 %t126, ptr %t103
  %t127 = load i1, ptr %t103
  br i1 %t127, label %L1028, label %L1024  ; try the next choice while none has matched
L1028:
  %t128 = add i8 0, 42
  %t129 = icmp eq i8 %a.elt, %t128
  %t130 = xor i1 %t129, 1
  %t131 = load i1, ptr %t103
  %t132 = and i1 %t131, %t130
  store i1 %t132, ptr %t103
  br label %L1024
L1024:
  %t133 = load i1, ptr %t103
  %t134 = xor i1 %t133, 1
  %t135 = xor i1 %t134, 1
  %t136 = zext i1 %t135 to i8
  %t137 = icmp ne i8 %t136, 0
  br i1 %t137, label %L1029, label %L1030  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1029:
  ; [sparrow-valkey_protocol.adb:53:10]
  ; RETURN from Element_At
  %t139 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i168 %t139

  ; -- ELSIF #1
  ; [sparrow-valkey_protocol.adb:54:7]
L1030:
  %t141 = load i32, ptr %last_line_s12155, !range !10
  %t142 = add i32 0, 0
  %t143 = icmp eq i32 %t141, %t142
  %t144 = zext i1 %t143 to i8
  %t145 = icmp ne i8 %t144, 0
  br i1 %t145, label %L1031, label %L1032  ; ELSIF cond
L1031:
  ; [sparrow-valkey_protocol.adb:55:10]
  ; RETURN from Element_At
  %t147 = load i168, ptr %incomplete_element_s12154, align 1  ; the result travels in registers
  %ss.mark.held.148 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.148)  ; leaving every secondary stack master
  ret i168 %t147
L1032:
  br label %L1021
  ; -- END IF
L1021:
  ; [sparrow-valkey_protocol.adb:58:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.150 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.150, ptr %ss.mark.149
  ; [sparrow-valkey_protocol.adb:59:10]
  ; CONST Line : ptr
  %t152 = getelementptr i8, ptr %line_s12156, i64 0  ; field
  %t153 = load i32, ptr %position_s12152, !range !7
  %t154 = add i32 0, 1
  %t156 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t153, i32 %t154)
  %t157 = extractvalue {i32, i1} %t156, 0
  %t158 = extractvalue {i32, i1} %t156, 1
  br i1 %t158, label %L1033, label %L1034, !prof !0
L1033:
  br label %L1003  ; arithmetic overflow
L1034:
  store i32 %t157, ptr %t152
  %t159 = getelementptr i8, ptr %line_s12156, i64 4  ; field
  %t160 = load i32, ptr %last_line_s12155, !range !10
  %t161 = add i32 0, 1
  %t163 = sub nsw i32 %t160, %t161  ; wrapping here is erroneous or impossible
  store i32 %t163, ptr %t159
  ; [sparrow-valkey_protocol.adb:60:10]
  ; CONST Next : i32
  %t164 = load i32, ptr %last_line_s12155, !range !10
  %t165 = add i32 0, 2
  %t167 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t164, i32 %t165)
  %t168 = extractvalue {i32, i1} %t167, 0
  %t169 = extractvalue {i32, i1} %t167, 1
  br i1 %t169, label %L1035, label %L1036, !prof !0
L1035:
  br label %L1003  ; arithmetic overflow
L1036:
  %t172 = icmp sge i32 %t168, 1
  %t173 = icmp sle i32 %t168, 2147483647
  %t174 = and i1 %t172, %t173
  br i1 %t174, label %L1038, label %L1037, !prof !1
L1037:
  br label %L1003  ; bound check
L1038:
  store i32 %t168, ptr %next_s12157
  ; [sparrow-valkey_protocol.adb:62:10]
  ; CASE statement
  ; -- evaluate selector expression
  ; apply Data (symbol)
  %t175 = load {ptr, ptr}, ptr %data_s12151
  %a.data.176 = extractvalue {ptr, ptr} %t175, 0
  %a.bounds.177 = extractvalue {ptr, ptr} %t175, 1
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds.177, i32 0
  %a1.first.179 = load i32, ptr %a1.first.addr.178
  %a1.last.addr.180 = getelementptr inbounds i32, ptr %a.bounds.177, i32 1
  %a1.last.181 = load i32, ptr %a1.last.addr.180
  %t182 = load i32, ptr %position_s12152, !range !7
  %a.last.183 = sext i32 %t182 to i64
  %t184 = sext i32 %a1.first.179 to i64
  %t185 = sext i32 %a1.last.181 to i64
  %index.offset.186 = sub i64 %a.last.183, %t184  ; index - first
  %t187 = sub i64 %t185, %t184
  %t188 = add i64 %t187, 1
  %t189 = icmp slt i64 %t188, 1
  %index.room.190 = select i1 %t189, i64 0, i64 %t188  ; the elements
  %index.outside.191 = icmp uge i64 %index.offset.186, %index.room.190
  br i1 %index.outside.191, label %L1039, label %L1040, !prof !0
L1039:
  br label %L1003  ; index check failed
L1040:
  %t192 = sext i32 %t182 to i64
  %t193 = sext i32 %a1.first.179 to i64
  %elt.offset.194 = sub nsw i64 %t192, %t193  ; index - A'FIRST
  %a.elt.addr.195 = getelementptr inbounds i8, ptr %a.data.176, i64 %elt.offset.194  ; &A (I)
  %a.elt.196 = load i8, ptr %a.elt.addr.195  ; A (I)
  ; -- dispatch 5 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %a.elt.196, label %L1046 [ i8 43, label %L1042 i8 45, label %L1043 i8 58, label %L1044 i8 36, label %L1045 i8 42, label %L1045 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L1042)
L1042:
  ; [sparrow-valkey_protocol.adb:64:16]
  ; RETURN from Element_At
  %t198 = getelementptr i8, ptr %t197, i64 0  ; field
  store i8 0, ptr %t198
  %t200 = getelementptr i8, ptr %t197, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t200, ptr %line_s12156, i64 8, i1 false)
  %t202 = getelementptr i8, ptr %t197, i64 9  ; field
  %t203 = add i64 0, 0
  store i64 %t203, ptr %t202
  %t204 = getelementptr i8, ptr %t197, i64 17  ; field
  %t205 = load i32, ptr %next_s12157, !range !7
  store i32 %t205, ptr %t204
  %t206 = load i168, ptr %t197, align 1  ; the result travels in registers
  %ss.mark.held.207 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.207)  ; leaving every secondary stack master
  ret i168 %t206
  ; -- alternative #2 body (L1043)
L1043:
  ; [sparrow-valkey_protocol.adb:66:16]
  ; RETURN from Element_At
  %t209 = getelementptr i8, ptr %t208, i64 0  ; field
  store i8 1, ptr %t209
  %t211 = getelementptr i8, ptr %t208, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t211, ptr %line_s12156, i64 8, i1 false)
  %t213 = getelementptr i8, ptr %t208, i64 9  ; field
  %t214 = add i64 0, 0
  store i64 %t214, ptr %t213
  %t215 = getelementptr i8, ptr %t208, i64 17  ; field
  %t216 = load i32, ptr %next_s12157, !range !7
  store i32 %t216, ptr %t215
  %t217 = load i168, ptr %t208, align 1  ; the result travels in registers
  %ss.mark.held.218 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.218)  ; leaving every secondary stack master
  ret i168 %t217
  ; -- alternative #3 body (L1044)
L1044:
  ; [sparrow-valkey_protocol.adb:68:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.220 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.220, ptr %ss.mark.219
  ; [sparrow-valkey_protocol.adb:69:19]
  ; CONST Value : ptr
  ; apply Number_Of (function)
  ; apply Data (symbol)
  %t222 = load {ptr, ptr}, ptr %data_s12151
  %a.data.223 = extractvalue {ptr, ptr} %t222, 0
  %a.bounds.224 = extractvalue {ptr, ptr} %t222, 1
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.224, i32 0
  %a1.first.226 = load i32, ptr %a1.first.addr.225
  %a1.last.addr.227 = getelementptr inbounds i32, ptr %a.bounds.224, i32 1
  %a1.last.228 = load i32, ptr %a1.last.addr.227
  %t229 = load i32, ptr %position_s12152, !range !7
  %t230 = add i32 0, 1
  %t232 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t229, i32 %t230)
  %t233 = extractvalue {i32, i1} %t232, 0
  %t234 = extractvalue {i32, i1} %t232, 1
  br i1 %t234, label %L1047, label %L1048, !prof !0
L1047:
  br label %L1003  ; arithmetic overflow
L1048:
  %t235 = load i32, ptr %last_line_s12155, !range !10
  %t236 = add i32 0, 1
  %t238 = sub nsw i32 %t235, %t236  ; wrapping here is erroneous or impossible
  %t239 = icmp slt i32 %t233, %a1.first.226
  %t240 = icmp sgt i32 %t233, %a1.last.228
  %t241 = or i1 %t239, %t240
  %t242 = icmp slt i32 %t238, %a1.first.226
  %t243 = or i1 %t241, %t242
  %t244 = icmp sgt i32 %t238, %a1.last.228
  %t245 = or i1 %t243, %t244
  %t246 = icmp sle i32 %t233, %t238
  %t247 = and i1 %t245, %t246
  br i1 %t247, label %L1049, label %L1050, !prof !0
L1049:
  br label %L1003  ; slice bound outside array
L1050:
  %t248 = sub i32 %t233, %a1.first.226
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.223, i32 %t248  ; &A (slice'FIRST)
  %a1.first.addr.251 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t233, ptr %a1.first.addr.251
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t238, ptr %a1.last.addr.252
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t255 = call ptr @sparrow__valkey_protocol__number_of_s2387233244({ptr, ptr} %fat)
  call void @llvm.memmove.p0.p0.i64(ptr %value_s12158, ptr %t255, i64 9, i1 false)
  ; [sparrow-valkey_protocol.adb:71:19]
  ; IF statement
  ; -- evaluate condition
  %t258 = getelementptr i8, ptr %value_s12158, i64 0  ; field
  %t259 = load i8, ptr %t258  ; .Valid
  %t261 = icmp ne i8 %t259, 0
  %t262 = xor i1 %t261, 1
  %t260 = zext i1 %t262 to i8
  %t263 = icmp ne i8 %t260, 0
  br i1 %t263, label %L1052, label %L1053  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1052:
  ; [sparrow-valkey_protocol.adb:72:22]
  ; RETURN from Element_At
  %t265 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.266 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.266)  ; leaving every secondary stack master
  ret i168 %t265
L1053:
  br label %L1051
  ; -- END IF
L1051:
  ; [sparrow-valkey_protocol.adb:74:19]
  ; RETURN from Element_At
  %t268 = getelementptr i8, ptr %t267, i64 0  ; field
  store i8 2, ptr %t268
  %t270 = getelementptr i8, ptr %t267, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t270, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t272 = getelementptr i8, ptr %t267, i64 9  ; field
  %t274 = getelementptr i8, ptr %value_s12158, i64 0  ; field
  %t275 = load i8, ptr %t274  ; .Valid
  %t277 = icmp eq i8 %t275, 1
  br i1 %t277, label %L1055, label %L1054, !prof !1
L1054:
  br label %L1003  ; discriminant check failed
L1055:
  %t278 = getelementptr i8, ptr %value_s12158, i64 1  ; field
  %t279 = load i64, ptr %t278  ; .Value
  store i64 %t279, ptr %t272
  %t280 = getelementptr i8, ptr %t267, i64 17  ; field
  %t281 = load i32, ptr %next_s12157, !range !7
  store i32 %t281, ptr %t280
  %t282 = load i168, ptr %t267, align 1  ; the result travels in registers
  %ss.mark.held.283 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.283)  ; leaving every secondary stack master
  ret i168 %t282
  ; -- alternative #4 body (L1045)
L1045:
  ; [sparrow-valkey_protocol.adb:77:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.285 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.285, ptr %ss.mark.284
  ; [sparrow-valkey_protocol.adb:78:19]
  ; CONST Count : ptr
  ; apply Number_Of (function)
  ; apply Data (symbol)
  %t287 = load {ptr, ptr}, ptr %data_s12151
  %a.data.288 = extractvalue {ptr, ptr} %t287, 0
  %a.bounds.289 = extractvalue {ptr, ptr} %t287, 1
  %a1.first.addr.290 = getelementptr inbounds i32, ptr %a.bounds.289, i32 0
  %a1.first.291 = load i32, ptr %a1.first.addr.290
  %a1.last.addr.292 = getelementptr inbounds i32, ptr %a.bounds.289, i32 1
  %a1.last.293 = load i32, ptr %a1.last.addr.292
  %t294 = load i32, ptr %position_s12152, !range !7
  %t295 = add i32 0, 1
  %t297 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t294, i32 %t295)
  %t298 = extractvalue {i32, i1} %t297, 0
  %t299 = extractvalue {i32, i1} %t297, 1
  br i1 %t299, label %L1056, label %L1057, !prof !0
L1056:
  br label %L1003  ; arithmetic overflow
L1057:
  %t300 = load i32, ptr %last_line_s12155, !range !10
  %t301 = add i32 0, 1
  %t303 = sub nsw i32 %t300, %t301  ; wrapping here is erroneous or impossible
  %t304 = icmp slt i32 %t298, %a1.first.291
  %t305 = icmp sgt i32 %t298, %a1.last.293
  %t306 = or i1 %t304, %t305
  %t307 = icmp slt i32 %t303, %a1.first.291
  %t308 = or i1 %t306, %t307
  %t309 = icmp sgt i32 %t303, %a1.last.293
  %t310 = or i1 %t308, %t309
  %t311 = icmp sle i32 %t298, %t303
  %t312 = and i1 %t310, %t311
  br i1 %t312, label %L1058, label %L1059, !prof !0
L1058:
  br label %L1003  ; slice bound outside array
L1059:
  %t313 = sub i32 %t298, %a1.first.291
  %slice.data.314 = getelementptr inbounds [1 x i8], ptr %a.data.288, i32 %t313  ; &A (slice'FIRST)
  %a1.first.addr.316 = getelementptr inbounds i32, ptr %a.bounds.slot.315, i32 0
  store i32 %t298, ptr %a1.first.addr.316
  %a1.last.addr.317 = getelementptr inbounds i32, ptr %a.bounds.slot.315, i32 1
  store i32 %t303, ptr %a1.last.addr.317
  %fat.data.318 = insertvalue {ptr, ptr} undef, ptr %slice.data.314, 0
  %fat.319 = insertvalue {ptr, ptr} %fat.data.318, ptr %a.bounds.slot.315, 1
  %t320 = call ptr @sparrow__valkey_protocol__number_of_s2387233244({ptr, ptr} %fat.319)
  call void @llvm.memmove.p0.p0.i64(ptr %count_s12159, ptr %t320, i64 9, i1 false)
  ; [sparrow-valkey_protocol.adb:80:19]
  ; IF statement
  ; -- evaluate condition
  %t323 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t324 = load i8, ptr %t323  ; .Valid
  %t326 = icmp ne i8 %t324, 0
  %t327 = xor i1 %t326, 1
  %t325 = zext i1 %t327 to i8
  %t328 = icmp ne i8 %t325, 0
  br label %Lorelse_check1063
Lorelse_check1063:
  br i1 %t328, label %Lorelse_done1062, label %Lorelse_right1061
Lorelse_right1061:
  %t330 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t331 = load i8, ptr %t330  ; .Valid
  %t333 = icmp eq i8 %t331, 1
  br i1 %t333, label %L1065, label %L1064, !prof !1
L1064:
  br label %L1003  ; discriminant check failed
L1065:
  %t334 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t335 = load i64, ptr %t334  ; .Value
  %t336 = add i32 0, 1
  %t339 = sub nsw i32 0, %t336  ; wrapping here is erroneous or impossible
  %t341 = sext i32 %t339 to i64
  %t340 = icmp slt i64 %t335, %t341
  %t342 = zext i1 %t340 to i8
  %t343 = icmp ne i8 %t342, 0
  br label %Lorelse_merge1066
Lorelse_merge1066:
  br label %Lorelse_done1062
Lorelse_done1062:
  %t344 = phi i1 [ true, %Lorelse_check1063 ], [ %t343, %Lorelse_merge1066 ]
  %t345 = zext i1 %t344 to i8
  %t346 = icmp ne i8 %t345, 0
  br i1 %t346, label %L1067, label %L1068  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1067:
  ; [sparrow-valkey_protocol.adb:81:22]
  ; RETURN from Element_At
  %t348 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.349 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.349)  ; leaving every secondary stack master
  ret i168 %t348

  ; -- ELSIF #1
  ; [sparrow-valkey_protocol.adb:82:19]
L1068:
  %t351 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t352 = load i8, ptr %t351  ; .Valid
  %t354 = icmp eq i8 %t352, 1
  br i1 %t354, label %L1070, label %L1069, !prof !1
L1069:
  br label %L1003  ; discriminant check failed
L1070:
  %t355 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t356 = load i64, ptr %t355  ; .Value
  %t357 = add i32 0, 1
  %t360 = sub nsw i32 0, %t357  ; wrapping here is erroneous or impossible
  %t362 = sext i32 %t360 to i64
  %t361 = icmp eq i64 %t356, %t362
  %t363 = zext i1 %t361 to i8
  %t364 = icmp ne i8 %t363, 0
  br i1 %t364, label %L1071, label %L1072  ; ELSIF cond
L1071:
  ; [sparrow-valkey_protocol.adb:83:22]
  ; RETURN from Element_At
  %t366 = getelementptr i8, ptr %t365, i64 0  ; field
  store i8 4, ptr %t366
  %t368 = getelementptr i8, ptr %t365, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t368, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t370 = getelementptr i8, ptr %t365, i64 9  ; field
  %t371 = add i64 0, 0
  store i64 %t371, ptr %t370
  %t372 = getelementptr i8, ptr %t365, i64 17  ; field
  %t373 = load i32, ptr %next_s12157, !range !7
  store i32 %t373, ptr %t372
  %t374 = load i168, ptr %t365, align 1  ; the result travels in registers
  %ss.mark.held.375 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.375)  ; leaving every secondary stack master
  ret i168 %t374

  ; -- ELSIF #2
  ; [sparrow-valkey_protocol.adb:84:19]
L1072:
  ; apply Data (symbol)
  %t376 = load {ptr, ptr}, ptr %data_s12151
  %a.data.377 = extractvalue {ptr, ptr} %t376, 0
  %a.bounds.378 = extractvalue {ptr, ptr} %t376, 1
  %a1.first.addr.379 = getelementptr inbounds i32, ptr %a.bounds.378, i32 0
  %a1.first.380 = load i32, ptr %a1.first.addr.379
  %a1.last.addr.381 = getelementptr inbounds i32, ptr %a.bounds.378, i32 1
  %a1.last.382 = load i32, ptr %a1.last.addr.381
  %t383 = load i32, ptr %position_s12152, !range !7
  %a.last.384 = sext i32 %t383 to i64
  %t385 = sext i32 %a1.first.380 to i64
  %t386 = sext i32 %a1.last.382 to i64
  %index.offset.387 = sub i64 %a.last.384, %t385  ; index - first
  %t388 = sub i64 %t386, %t385
  %t389 = add i64 %t388, 1
  %t390 = icmp slt i64 %t389, 1
  %index.room.391 = select i1 %t390, i64 0, i64 %t389  ; the elements
  %index.outside.392 = icmp uge i64 %index.offset.387, %index.room.391
  br i1 %index.outside.392, label %L1073, label %L1074, !prof !0
L1073:
  br label %L1003  ; index check failed
L1074:
  %t393 = sext i32 %t383 to i64
  %t394 = sext i32 %a1.first.380 to i64
  %elt.offset.395 = sub nsw i64 %t393, %t394  ; index - A'FIRST
  %a.elt.addr.396 = getelementptr inbounds i8, ptr %a.data.377, i64 %elt.offset.395  ; &A (I)
  %a.elt.397 = load i8, ptr %a.elt.addr.396  ; A (I)
  %t398 = add i8 0, 42
  %t399 = icmp eq i8 %a.elt.397, %t398
  %t400 = zext i1 %t399 to i8
  %t401 = icmp ne i8 %t400, 0
  br i1 %t401, label %L1075, label %L1076  ; ELSIF cond
L1075:
  ; [sparrow-valkey_protocol.adb:85:22]
  ; IF statement
  ; -- evaluate condition
  %t403 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t404 = load i8, ptr %t403  ; .Valid
  %t406 = icmp eq i8 %t404, 1
  br i1 %t406, label %L1079, label %L1078, !prof !1
L1078:
  br label %L1003  ; discriminant check failed
L1079:
  %t407 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t408 = load i64, ptr %t407  ; .Value
  %t411 = sext i32 1000000 to i64
  %t410 = icmp sgt i64 %t408, %t411
  %t412 = zext i1 %t410 to i8
  %t413 = icmp ne i8 %t412, 0
  br i1 %t413, label %L1080, label %L1081  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1080:
  ; [sparrow-valkey_protocol.adb:86:25]
  ; RETURN from Element_At
  %t415 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.416 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.416)  ; leaving every secondary stack master
  ret i168 %t415
L1081:
  br label %L1077
  ; -- END IF
L1077:
  ; [sparrow-valkey_protocol.adb:88:22]
  ; RETURN from Element_At
  %t418 = getelementptr i8, ptr %t417, i64 0  ; field
  store i8 5, ptr %t418
  %t420 = getelementptr i8, ptr %t417, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t420, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t422 = getelementptr i8, ptr %t417, i64 9  ; field
  %t424 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t425 = load i8, ptr %t424  ; .Valid
  %t427 = icmp eq i8 %t425, 1
  br i1 %t427, label %L1083, label %L1082, !prof !1
L1082:
  br label %L1003  ; discriminant check failed
L1083:
  %t428 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t429 = load i64, ptr %t428  ; .Value
  store i64 %t429, ptr %t422
  %t430 = getelementptr i8, ptr %t417, i64 17  ; field
  %t431 = load i32, ptr %next_s12157, !range !7
  store i32 %t431, ptr %t430
  %t432 = load i168, ptr %t417, align 1  ; the result travels in registers
  %ss.mark.held.433 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.433)  ; leaving every secondary stack master
  ret i168 %t432

  ; -- ELSIF #3
  ; [sparrow-valkey_protocol.adb:89:19]
L1076:
  %t435 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t436 = load i8, ptr %t435  ; .Valid
  %t438 = icmp eq i8 %t436, 1
  br i1 %t438, label %L1085, label %L1084, !prof !1
L1084:
  br label %L1003  ; discriminant check failed
L1085:
  %t439 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t440 = load i64, ptr %t439  ; .Value
  %t443 = sext i32 536870912 to i64
  %t442 = icmp sgt i64 %t440, %t443
  %t444 = zext i1 %t442 to i8
  %t445 = icmp ne i8 %t444, 0
  br i1 %t445, label %L1086, label %L1087  ; ELSIF cond
L1086:
  ; [sparrow-valkey_protocol.adb:90:22]
  ; RETURN from Element_At
  %t447 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.448 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.448)  ; leaving every secondary stack master
  ret i168 %t447

  ; -- ELSIF #4
  ; [sparrow-valkey_protocol.adb:91:19]
L1087:
  %t449 = load i32, ptr %next_s12157, !range !7
  %t451 = load {ptr, ptr}, ptr %data_s12151
  %a.bounds.452 = extractvalue {ptr, ptr} %t451, 1
  %a1.last.addr.453 = getelementptr inbounds i32, ptr %a.bounds.452, i32 1
  %a1.last.454 = load i32, ptr %a1.last.addr.453
  %t455 = icmp sgt i32 %t449, %a1.last.454
  %t456 = zext i1 %t455 to i8
  %t457 = icmp ne i8 %t456, 0
  br label %Lorelse_check1090
Lorelse_check1090:
  br i1 %t457, label %Lorelse_done1089, label %Lorelse_right1088
Lorelse_right1088:
  ; apply Long (type conversion)
  %t459 = load {ptr, ptr}, ptr %data_s12151
  %a.bounds.460 = extractvalue {ptr, ptr} %t459, 1
  %a1.last.addr.461 = getelementptr inbounds i32, ptr %a.bounds.460, i32 1
  %a1.last.462 = load i32, ptr %a1.last.addr.461
  %t463 = load i32, ptr %next_s12157, !range !7
  %t465 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.462, i32 %t463)
  %t466 = extractvalue {i32, i1} %t465, 0
  %t467 = extractvalue {i32, i1} %t465, 1
  br i1 %t467, label %L1091, label %L1092, !prof !0
L1091:
  br label %L1003  ; arithmetic overflow
L1092:
  %t468 = sext i32 %t466 to i64
  %t470 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t471 = load i8, ptr %t470  ; .Valid
  %t473 = icmp eq i8 %t471, 1
  br i1 %t473, label %L1094, label %L1093, !prof !1
L1093:
  br label %L1003  ; discriminant check failed
L1094:
  %t474 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t475 = load i64, ptr %t474  ; .Value
  %t476 = add i32 0, 1
  %t478 = sext i32 %t476 to i64
  %t479 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t475, i64 %t478)
  %t480 = extractvalue {i64, i1} %t479, 0
  %t481 = extractvalue {i64, i1} %t479, 1
  br i1 %t481, label %L1095, label %L1096, !prof !0
L1095:
  br label %L1003  ; arithmetic overflow
L1096:
  %t482 = icmp slt i64 %t468, %t480
  %t483 = zext i1 %t482 to i8
  %t484 = icmp ne i8 %t483, 0
  br label %Lorelse_merge1097
Lorelse_merge1097:
  br label %Lorelse_done1089
Lorelse_done1089:
  %t485 = phi i1 [ true, %Lorelse_check1090 ], [ %t484, %Lorelse_merge1097 ]
  %t486 = zext i1 %t485 to i8
  %t487 = icmp ne i8 %t486, 0
  br i1 %t487, label %L1098, label %L1099  ; ELSIF cond
L1098:
  ; [sparrow-valkey_protocol.adb:92:22]
  ; RETURN from Element_At
  %t489 = load i168, ptr %incomplete_element_s12154, align 1  ; the result travels in registers
  %ss.mark.held.490 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.490)  ; leaving every secondary stack master
  ret i168 %t489
L1099:
  br label %L1060
  ; -- END IF
L1060:
  ; [sparrow-valkey_protocol.adb:94:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-valkey_protocol.adb:95:22]
  ; CONST Text_Last : i32
  %t491 = load i32, ptr %next_s12157, !range !7
  ; apply NATURAL (type conversion)
  %t493 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t494 = load i8, ptr %t493  ; .Valid
  %t496 = icmp eq i8 %t494, 1
  br i1 %t496, label %L1101, label %L1100, !prof !1
L1100:
  br label %L1003  ; discriminant check failed
L1101:
  %t497 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t498 = load i64, ptr %t497  ; .Value
  %t501 = sext i32 0 to i64
  %t502 = sext i32 2147483647 to i64
  %t503 = icmp sge i64 %t498, %t501
  %t504 = icmp sle i64 %t498, %t502
  %t505 = and i1 %t503, %t504
  br i1 %t505, label %L1103, label %L1102, !prof !1
L1102:
  br label %L1003  ; bound check
L1103:
  %t506 = trunc i64 %t498 to i32
  %t508 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t491, i32 %t506)
  %t509 = extractvalue {i32, i1} %t508, 0
  %t510 = extractvalue {i32, i1} %t508, 1
  br i1 %t510, label %L1104, label %L1105, !prof !0
L1104:
  br label %L1003  ; arithmetic overflow
L1105:
  %t511 = add i32 0, 1
  %t513 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t509, i32 %t511)
  %t514 = extractvalue {i32, i1} %t513, 0
  %t515 = extractvalue {i32, i1} %t513, 1
  br i1 %t515, label %L1106, label %L1107, !prof !0
L1106:
  br label %L1003  ; arithmetic overflow
L1107:
  store i32 %t514, ptr %text_last_s12160
  ; [sparrow-valkey_protocol.adb:97:22]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t516 = load {ptr, ptr}, ptr %data_s12151
  %a.data.517 = extractvalue {ptr, ptr} %t516, 0
  %a.bounds.518 = extractvalue {ptr, ptr} %t516, 1
  %a1.first.addr.519 = getelementptr inbounds i32, ptr %a.bounds.518, i32 0
  %a1.first.520 = load i32, ptr %a1.first.addr.519
  %a1.last.addr.521 = getelementptr inbounds i32, ptr %a.bounds.518, i32 1
  %a1.last.522 = load i32, ptr %a1.last.addr.521
  %t523 = load i32, ptr %text_last_s12160, !range !10
  %t524 = add i32 0, 1
  %t526 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t523, i32 %t524)
  %t527 = extractvalue {i32, i1} %t526, 0
  %t528 = extractvalue {i32, i1} %t526, 1
  br i1 %t528, label %L1109, label %L1110, !prof !0
L1109:
  br label %L1003  ; arithmetic overflow
L1110:
  %t529 = load i32, ptr %text_last_s12160, !range !10
  %t530 = add i32 0, 2
  %t532 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t529, i32 %t530)
  %t533 = extractvalue {i32, i1} %t532, 0
  %t534 = extractvalue {i32, i1} %t532, 1
  br i1 %t534, label %L1111, label %L1112, !prof !0
L1111:
  br label %L1003  ; arithmetic overflow
L1112:
  %t535 = icmp slt i32 %t527, %a1.first.520
  %t536 = icmp sgt i32 %t527, %a1.last.522
  %t537 = or i1 %t535, %t536
  %t538 = icmp slt i32 %t533, %a1.first.520
  %t539 = or i1 %t537, %t538
  %t540 = icmp sgt i32 %t533, %a1.last.522
  %t541 = or i1 %t539, %t540
  %t542 = icmp sle i32 %t527, %t533
  %t543 = and i1 %t541, %t542
  br i1 %t543, label %L1113, label %L1114, !prof !0
L1113:
  br label %L1003  ; slice bound outside array
L1114:
  %t544 = sub i32 %t527, %a1.first.520
  %slice.data.545 = getelementptr inbounds [1 x i8], ptr %a.data.517, i32 %t544  ; &A (slice'FIRST)
  %a1.first.addr.547 = getelementptr inbounds i32, ptr %a.bounds.slot.546, i32 0
  store i32 %t527, ptr %a1.first.addr.547
  %a1.last.addr.548 = getelementptr inbounds i32, ptr %a.bounds.slot.546, i32 1
  store i32 %t533, ptr %a1.last.addr.548
  %fat.data.549 = insertvalue {ptr, ptr} undef, ptr %slice.data.545, 0
  %fat.550 = insertvalue {ptr, ptr} %fat.data.549, ptr %a.bounds.slot.546, 1
  %t551 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  %a.bounds.552 = extractvalue {ptr, ptr} %fat.550, 1
  %a1.first.addr.553 = getelementptr inbounds i32, ptr %a.bounds.552, i32 0
  %a1.first.554 = load i32, ptr %a1.first.addr.553
  %a1.last.addr.555 = getelementptr inbounds i32, ptr %a.bounds.552, i32 1
  %a1.last.556 = load i32, ptr %a1.last.addr.555
  %t557 = sext i32 %a1.first.554 to i64
  %t558 = sext i32 %a1.last.556 to i64
  %t559 = sub i64 %t558, %t557
  %t560 = add i64 %t559, 1
  %t561 = icmp sgt i64 %t557, %t558
  %t562 = select i1 %t561, i64 0, i64 %t560
  %a.bounds.563 = extractvalue {ptr, ptr} %t551, 1
  %a1.first.addr.564 = getelementptr inbounds i32, ptr %a.bounds.563, i32 0
  %a1.first.565 = load i32, ptr %a1.first.addr.564
  %a1.last.addr.566 = getelementptr inbounds i32, ptr %a.bounds.563, i32 1
  %a1.last.567 = load i32, ptr %a1.last.addr.566
  %t568 = sext i32 %a1.first.565 to i64
  %t569 = sext i32 %a1.last.567 to i64
  %t570 = sub i64 %t569, %t568
  %t571 = add i64 %t570, 1
  %t572 = icmp sgt i64 %t568, %t569
  %t573 = select i1 %t572, i64 0, i64 %t571
  %t574 = icmp eq i64 %t562, %t573
  %a.data.575 = extractvalue {ptr, ptr} %fat.550, 0
  %a.data.576 = extractvalue {ptr, ptr} %t551, 0
  %t577 = icmp eq i64 %t562, 0
  %t578 = icmp eq i64 %t573, 0
  %t579 = and i1 %t577, %t578
  store i1 %t574, ptr %t580
  br i1 %t574, label %L1115, label %L1116
L1115:
  %t581 = call i32 @memcmp (ptr %a.data.575, ptr %a.data.576, i64 %t562)
  %t582 = icmp eq i32 %t581, 0
  store i1 %t582, ptr %t580
  br label %L1116
L1116:
  %t583 = load i1, ptr %t580
  %t584 = or i1 %t579, %t583
  %t585 = xor i1 %t584, 1
  %t586 = zext i1 %t585 to i8
  %t587 = icmp ne i8 %t586, 0
  br i1 %t587, label %L1117, label %L1118  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1117:
  ; [sparrow-valkey_protocol.adb:98:25]
  ; RETURN from Element_At
  %t589 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.590 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.590)  ; leaving every secondary stack master
  ret i168 %t589
L1118:
  br label %L1108
  ; -- END IF
L1108:
  ; [sparrow-valkey_protocol.adb:100:22]
  ; RETURN from Element_At
  %t592 = getelementptr i8, ptr %t591, i64 0  ; field
  store i8 3, ptr %t592
  %t594 = getelementptr i8, ptr %t591, i64 1  ; field
  %t595 = getelementptr i8, ptr %t594, i64 0  ; field
  %t596 = load i32, ptr %next_s12157, !range !7
  store i32 %t596, ptr %t595
  %t597 = getelementptr i8, ptr %t594, i64 4  ; field
  %t598 = load i32, ptr %text_last_s12160, !range !10
  store i32 %t598, ptr %t597
  %t599 = getelementptr i8, ptr %t591, i64 9  ; field
  %t600 = add i64 0, 0
  store i64 %t600, ptr %t599
  %t601 = getelementptr i8, ptr %t591, i64 17  ; field
  %t602 = load i32, ptr %text_last_s12160, !range !10
  %t603 = add i32 0, 3
  %t605 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t602, i32 %t603)
  %t606 = extractvalue {i32, i1} %t605, 0
  %t607 = extractvalue {i32, i1} %t605, 1
  br i1 %t607, label %L1119, label %L1120, !prof !0
L1119:
  br label %L1003  ; arithmetic overflow
L1120:
  %t610 = icmp sge i32 %t606, 1
  %t611 = icmp sle i32 %t606, 2147483647
  %t612 = and i1 %t610, %t611
  br i1 %t612, label %L1122, label %L1121, !prof !1
L1121:
  br label %L1003  ; bound check
L1122:
  store i32 %t606, ptr %t601
  %t613 = load i168, ptr %t591, align 1  ; the result travels in registers
  %ss.mark.held.614 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.614)  ; leaving every secondary stack master
  ret i168 %t613
  ; -- alternative #5 body (L1046)
L1046:
  ; [sparrow-valkey_protocol.adb:105:16]
  ; RETURN from Element_At
  %t616 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.617 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.617)  ; leaving every secondary stack master
  ret i168 %t616
  ; -- END CASE (L1041)
L1041:
  %ss.mark.held.618 = load { ptr, i64, i64 }, ptr %ss.mark.149
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.618)  ; secondary stack master left
  %ss.mark.held.619 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.619)  ; secondary stack master left
  br label %L1123
L1123:
  %t620 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t620)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Scan
  ; [sparrow-valkey_protocol.adb:110:4]
; ============================================================
define linkonce_odr ptr @sparrow__valkey_protocol__scan_s3792768632({ptr, ptr} %p0) {
entry:
  %data_s12161 = alloca {ptr, ptr}
  %position_s12162 = alloca i32
  %pending_s12163 = alloca i64
  %total_s12164 = alloca i64
  %item_s12165 = alloca [21 x i8], align 8  ; record type
  %t40 = alloca i168, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1125, label %L1124, !prof !1  ; stack extent probe
L1124:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1125
L1125:
  store {ptr, ptr} %p0, ptr %data_s12161
  ; [sparrow-valkey_protocol.adb:111:7]
  ; VAR Position : i32
  %t6 = load {ptr, ptr}, ptr %data_s12161
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %position_s12162
  ; [sparrow-valkey_protocol.adb:112:7]
  ; VAR Pending : i64
  %t10 = add i32 0, 1
  ; bound check omitted: the operands confine the value to Long
  %t11 = sext i32 %t10 to i64
  store i64 %t11, ptr %pending_s12163
  ; [sparrow-valkey_protocol.adb:113:7]
  ; VAR Total : i64
  %t12 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t13 = sext i32 %t12 to i64
  store i64 %t13, ptr %total_s12164
  ; [sparrow-valkey_protocol.adb:115:7]
  ; IF statement
  ; -- evaluate condition
  %t15 = load {ptr, ptr}, ptr %data_s12161
  %a.bounds.16 = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds.16, i32 0
  %a1.first.18 = load i32, ptr %a1.first.addr.17
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.16, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = sext i32 %a1.first.18 to i64
  %t22 = sext i32 %a1.last to i64
  %t23 = sub i64 %t22, %t21
  %t24 = add i64 %t23, 1
  %t25 = icmp sgt i64 %t21, %t22
  %t26 = select i1 %t25, i64 0, i64 %t24
  %t27 = add i32 0, 0
  %t29 = sext i32 %t27 to i64
  %t28 = icmp eq i64 %t26, %t29
  %t30 = zext i1 %t28 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L1127, label %L1128  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1127:
  ; [sparrow-valkey_protocol.adb:116:10]
  ; RETURN from Scan
  %t32 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t33 = getelementptr i8, ptr %t32, i64 0  ; field
  store i8 1, ptr %t33
  ret ptr %t32
L1128:
  br label %L1126
  ; -- END IF
L1126:
  ; [sparrow-valkey_protocol.adb:118:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1129
  ; -- loop header (L1129)
L1129:
  br label %L1130
  ; -- loop body (L1130)
L1130:
  ; [sparrow-valkey_protocol.adb:119:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-valkey_protocol.adb:120:13]
  ; CONST Item : ptr
  ; apply Element_At (function)
  %t37 = load {ptr, ptr}, ptr %data_s12161
  %t38 = load i32, ptr %position_s12162, !range !7
  %t39 = call i168 @sparrow__valkey_protocol__element_at_s3526941882({ptr, ptr} %t37, i32 %t38)
  store i168 %t39, ptr %t40, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12165, ptr %t40, i64 21, i1 false)
  ; [sparrow-valkey_protocol.adb:122:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t43 = getelementptr i8, ptr %item_s12165, i64 0  ; field
  %t44 = load i8, ptr %t43  ; .Kind
  ; -- dispatch 4 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t44, label %L1136 [ i8 6, label %L1133 i8 7, label %L1134 i8 5, label %L1135 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L1133)
L1133:
  ; [sparrow-valkey_protocol.adb:124:19]
  ; RETURN from Scan
  %t45 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t46 = getelementptr i8, ptr %t45, i64 0  ; field
  store i8 1, ptr %t46
  ret ptr %t45
  ; -- alternative #2 body (L1134)
L1134:
  ; [sparrow-valkey_protocol.adb:126:19]
  ; RETURN from Scan
  %t48 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t49 = getelementptr i8, ptr %t48, i64 0  ; field
  store i8 2, ptr %t49
  ret ptr %t48
  ; -- alternative #3 body (L1135)
L1135:
  ; [sparrow-valkey_protocol.adb:128:19]
  ; IF statement
  ; -- evaluate condition
  %t52 = getelementptr i8, ptr %item_s12165, i64 9  ; field
  %t53 = load i64, ptr %t52  ; .Number
  %t55 = load i64, ptr %total_s12164
  %t57 = sext i32 1000000 to i64
  %t58 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t57, i64 %t55)
  %t59 = extractvalue {i64, i1} %t58, 0
  %t60 = extractvalue {i64, i1} %t58, 1
  br i1 %t60, label %L1138, label %L1139, !prof !0
L1138:
  br label %L1140
L1140:
  %t61 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t61)  ; arithmetic overflow
  unreachable
L1139:
  %t62 = icmp sgt i64 %t53, %t59
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br i1 %t64, label %L1141, label %L1142  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1141:
  ; [sparrow-valkey_protocol.adb:129:22]
  ; RETURN from Scan
  %t65 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t66 = getelementptr i8, ptr %t65, i64 0  ; field
  store i8 2, ptr %t66
  ret ptr %t65
L1142:
  br label %L1137
  ; -- END IF
L1137:
  ; [sparrow-valkey_protocol.adb:131:19]
  ; ASSIGN Total :=
  %t68 = load i64, ptr %total_s12164
  %t70 = getelementptr i8, ptr %item_s12165, i64 9  ; field
  %t71 = load i64, ptr %t70  ; .Number
  %t73 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t68, i64 %t71)
  %t74 = extractvalue {i64, i1} %t73, 0
  %t75 = extractvalue {i64, i1} %t73, 1
  br i1 %t75, label %L1143, label %L1144, !prof !0
L1143:
  br label %L1140  ; arithmetic overflow
L1144:
  store i64 %t74, ptr %total_s12164  ; assignment
  ; [sparrow-valkey_protocol.adb:132:19]
  ; ASSIGN Pending :=
  %t77 = load i64, ptr %pending_s12163
  %t78 = add i32 0, 1
  %t80 = sext i32 %t78 to i64
  %t81 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t77, i64 %t80)
  %t82 = extractvalue {i64, i1} %t81, 0
  %t83 = extractvalue {i64, i1} %t81, 1
  br i1 %t83, label %L1145, label %L1146, !prof !0
L1145:
  br label %L1140  ; arithmetic overflow
L1146:
  %t85 = getelementptr i8, ptr %item_s12165, i64 9  ; field
  %t86 = load i64, ptr %t85  ; .Number
  %t88 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t82, i64 %t86)
  %t89 = extractvalue {i64, i1} %t88, 0
  %t90 = extractvalue {i64, i1} %t88, 1
  br i1 %t90, label %L1147, label %L1148, !prof !0
L1147:
  br label %L1140  ; arithmetic overflow
L1148:
  store i64 %t89, ptr %pending_s12163  ; assignment
  br label %L1132
  ; -- alternative #4 body (L1136)
L1136:
  ; [sparrow-valkey_protocol.adb:134:19]
  ; ASSIGN Pending :=
  %t92 = load i64, ptr %pending_s12163
  %t93 = add i32 0, 1
  %t95 = sext i32 %t93 to i64
  %t96 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t92, i64 %t95)
  %t97 = extractvalue {i64, i1} %t96, 0
  %t98 = extractvalue {i64, i1} %t96, 1
  br i1 %t98, label %L1149, label %L1150, !prof !0
L1149:
  br label %L1140  ; arithmetic overflow
L1150:
  store i64 %t97, ptr %pending_s12163  ; assignment
  br label %L1132
  ; -- END CASE (L1132)
L1132:
  ; [sparrow-valkey_protocol.adb:136:13]
  ; IF statement
  ; -- evaluate condition
  %t100 = load i64, ptr %pending_s12163
  %t101 = add i32 0, 0
  %t103 = sext i32 %t101 to i64
  %t102 = icmp eq i64 %t100, %t103
  %t104 = zext i1 %t102 to i8
  %t105 = icmp ne i8 %t104, 0
  br i1 %t105, label %L1152, label %L1153  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1152:
  ; [sparrow-valkey_protocol.adb:137:16]
  ; RETURN from Scan
  %t106 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t107 = getelementptr i8, ptr %t106, i64 0  ; field
  store i8 0, ptr %t107
  %t109 = getelementptr i8, ptr %t106, i64 1  ; field
  %t111 = getelementptr i8, ptr %item_s12165, i64 17  ; field
  %t112 = load i32, ptr %t111  ; .Next
  %t114 = load {ptr, ptr}, ptr %data_s12161
  %a.bounds.115 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %t119 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t112, i32 %a1.first.117)
  %t120 = extractvalue {i32, i1} %t119, 0
  %t121 = extractvalue {i32, i1} %t119, 1
  br i1 %t121, label %L1154, label %L1155, !prof !0
L1154:
  br label %L1140  ; arithmetic overflow
L1155:
  store i32 %t120, ptr %t109
  ret ptr %t106

  ; -- ELSIF #1
  ; [sparrow-valkey_protocol.adb:138:13]
L1153:
  %t123 = getelementptr i8, ptr %item_s12165, i64 17  ; field
  %t124 = load i32, ptr %t123  ; .Next
  %t126 = load {ptr, ptr}, ptr %data_s12161
  %a.bounds.127 = extractvalue {ptr, ptr} %t126, 1
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.127, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %t130 = icmp sgt i32 %t124, %a1.last.129
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br i1 %t132, label %L1156, label %L1157  ; ELSIF cond
L1156:
  ; [sparrow-valkey_protocol.adb:139:16]
  ; RETURN from Scan
  %t133 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t134 = getelementptr i8, ptr %t133, i64 0  ; field
  store i8 1, ptr %t134
  ret ptr %t133

  ; -- ELSIF #2
  ; [sparrow-valkey_protocol.adb:140:13]
L1157:
  %t136 = load i64, ptr %pending_s12163
  %t137 = add i32 0, 1000001
  %t139 = sext i32 %t137 to i64
  %t138 = icmp sgt i64 %t136, %t139
  %t140 = zext i1 %t138 to i8
  %t141 = icmp ne i8 %t140, 0
  br i1 %t141, label %L1158, label %L1159  ; ELSIF cond
L1158:
  ; [sparrow-valkey_protocol.adb:141:16]
  ; RETURN from Scan
  %t142 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t143 = getelementptr i8, ptr %t142, i64 0  ; field
  store i8 2, ptr %t143
  ret ptr %t142
L1159:
  br label %L1151
  ; -- END IF
L1151:
  ; [sparrow-valkey_protocol.adb:143:13]
  ; ASSIGN Position :=
  %t146 = getelementptr i8, ptr %item_s12165, i64 17  ; field
  %t147 = load i32, ptr %t146  ; .Next
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t147, ptr %position_s12162  ; assignment
  ; -- back to loop header
  br label %L1129
  ; -- END LOOP (L1131)
L1131:
  br label %L1160
L1160:
  %t149 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t149)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Header
  ; [sparrow-valkey_protocol.adb:148:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__valkey_protocol__header_s4000210170(i32 %p0) inlinehint {
entry:
  %count_s12166 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1162, label %L1161, !prof !1  ; stack extent probe
L1161:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1162
L1162:
  store i32 %p0, ptr %count_s12166
  ; [sparrow-valkey_protocol.adb:149:42]
  ; RETURN from Header
  %t5 = getelementptr [1 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t8 = load i32, ptr %count_s12166, !range !7
  ; bound check omitted: the operands confine the value to Long
  %t9 = sext i32 %t8 to i64
  %t10 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t9)
  %t11 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.18 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a1.last.addr.21 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.22 = load i32, ptr %a1.last.addr.21
  %a.data.23 = extractvalue {ptr, ptr} %t10, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %a.data.29 = extractvalue {ptr, ptr} %t11, 0
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = sext i32 %a1.first.20 to i64
  %t37 = sext i32 %a1.last.22 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = add i64 %t35, %t41
  %t43 = sext i32 %a1.first.26 to i64
  %t44 = sext i32 %a1.last.28 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = add i64 %t42, %t48
  %t50 = icmp eq i64 %t35, 0
  %t51 = select i1 %t50, i32 %a1.first.20, i32 %a1.first  ; result low (null-left → right's low)
  %t52 = icmp eq i64 %t42, 0
  %t53 = select i1 %t52, i32 %a1.first.26, i32 %t51  ; result low (null-left → right's low)
  %t54 = sext i32 %t53 to i64
  %t55 = add i64 %t54, %t49
  %t56 = sub i64 %t55, 1  ; low + total_len - 1
  %t57 = sext i32 %a1.last.28 to i64
  %t58 = select i1 %t52, i64 %t57, i64 %t56  ; result high (null-left → right's high)
  %t59 = icmp ne i64 %t49, 0
  %t61 = sext i32 2147483647 to i64
  %t62 = icmp sgt i64 %t58, %t61
  %t63 = and i1 %t62, %t59  ; upper-bound check (non-null result)
  br i1 %t63, label %L1163, label %L1164, !prof !0
L1163:
  br label %L1165
L1165:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t64)  ; catenation result upper bound exceeds index subtype
  unreachable
L1164:
  %a.block.bytes = add i64 %t49, 8  ; bounds and elements together
  %a.bounds.66 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.67 = getelementptr i8, ptr %a.bounds.66, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.67, ptr %a.data, i64 %t35, i1 false)
  %t68 = getelementptr i8, ptr %a.data.67, i64 %t35
  call void @llvm.memcpy.p0.p0.i64(ptr %t68, ptr %a.data.23, i64 %t41, i1 false)
  %t69 = add i64 %t35, %t41  ; past operand 2
  %t70 = getelementptr i8, ptr %a.data.67, i64 %t69
  call void @llvm.memcpy.p0.p0.i64(ptr %t70, ptr %a.data.29, i64 %t48, i1 false)
  %t71 = trunc i64 %t58 to i32
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  store i32 %t53, ptr %a1.first.addr.72
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  store i32 %t71, ptr %a1.last.addr.73
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %a.data.67, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr %a.bounds.66, 1
  ret {ptr, ptr} %fat.75
}


; ============================================================
; PROCEDURE Append_Argument
  ; [sparrow-valkey_protocol.adb:151:4]
; ============================================================
define linkonce_odr void @sparrow__valkey_protocol__append_argument_s3228682939(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %argument_s12168 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1167, label %L1166, !prof !1  ; stack extent probe
L1166:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1167
L1167:
  %to_s12167 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %argument_s12168
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey_protocol.adb:152:7]
  ; CALL Append
  ; apply Append (procedure)
  %t8 = getelementptr [1 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t12 = load {ptr, ptr}, ptr %argument_s12168
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = sext i32 %a1.first to i64
  %t19 = sext i32 %a1.last to i64
  %t20 = sub i64 %t19, %t18
  %t21 = add i64 %t20, 1
  %t22 = icmp sgt i64 %t18, %t19
  %t23 = select i1 %t22, i64 0, i64 %t21
  %t24 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t23)
  %t25 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  %a.bounds.26 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %a.data.37 = extractvalue {ptr, ptr} %t24, 0
  %a.bounds.38 = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %a.data.43 = extractvalue {ptr, ptr} %t25, 0
  %t44 = sext i32 %a1.first.28 to i64
  %t45 = sext i32 %a1.last.30 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = sext i32 %a1.first.34 to i64
  %t51 = sext i32 %a1.last.36 to i64
  %t52 = sub i64 %t51, %t50
  %t53 = add i64 %t52, 1
  %t54 = icmp sgt i64 %t50, %t51
  %t55 = select i1 %t54, i64 0, i64 %t53
  %t56 = add i64 %t49, %t55
  %t57 = sext i32 %a1.first.40 to i64
  %t58 = sext i32 %a1.last.42 to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = add i64 %t56, %t62
  %t64 = icmp eq i64 %t49, 0
  %t65 = select i1 %t64, i32 %a1.first.34, i32 %a1.first.28  ; result low (null-left → right's low)
  %t66 = icmp eq i64 %t56, 0
  %t67 = select i1 %t66, i32 %a1.first.40, i32 %t65  ; result low (null-left → right's low)
  %t68 = sext i32 %t67 to i64
  %t69 = add i64 %t68, %t63
  %t70 = sub i64 %t69, 1  ; low + total_len - 1
  %t71 = sext i32 %a1.last.42 to i64
  %t72 = select i1 %t66, i64 %t71, i64 %t70  ; result high (null-left → right's high)
  %t73 = icmp ne i64 %t63, 0
  %t75 = sext i32 2147483647 to i64
  %t76 = icmp sgt i64 %t72, %t75
  %t77 = and i1 %t76, %t73  ; upper-bound check (non-null result)
  br i1 %t77, label %L1168, label %L1169, !prof !0
L1168:
  br label %L1170
L1170:
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t78)  ; catenation result upper bound exceeds index subtype
  unreachable
L1169:
  %a.block.bytes = add i64 %t63, 8  ; bounds and elements together
  %a.bounds.80 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.81 = getelementptr i8, ptr %a.bounds.80, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.81, ptr %a.data, i64 %t49, i1 false)
  %t82 = getelementptr i8, ptr %a.data.81, i64 %t49
  call void @llvm.memcpy.p0.p0.i64(ptr %t82, ptr %a.data.37, i64 %t55, i1 false)
  %t83 = add i64 %t49, %t55  ; past operand 2
  %t84 = getelementptr i8, ptr %a.data.81, i64 %t83
  call void @llvm.memcpy.p0.p0.i64(ptr %t84, ptr %a.data.43, i64 %t62, i1 false)
  %t85 = trunc i64 %t72 to i32
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  store i32 %t67, ptr %a1.first.addr.86
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  store i32 %t85, ptr %a1.last.addr.87
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %a.data.81, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr %a.bounds.80, 1
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12167, {ptr, ptr} %fat.89)
  ; [sparrow-valkey_protocol.adb:153:7]
  ; CALL Append
  ; apply Append (procedure)
  %t91 = load {ptr, ptr}, ptr %argument_s12168
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12167, {ptr, ptr} %t91)
  ; [sparrow-valkey_protocol.adb:154:7]
  ; CALL Append
  ; apply Append (procedure)
  %t93 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12167, {ptr, ptr} %t93)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define linkonce_odr void @sparrow__valkey_protocol___elab() {
entry:
  %t6 = alloca [2 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; elaborate CRLF
  %t5 = getelementptr i8, ptr @sparrow__valkey_protocol__crlf.data, i64 0
  %t10 = zext i8 13 to i32
  %t11 = icmp sge i32 %t10, 0
  %t12 = icmp sle i32 %t10, 255
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L1174, label %L1173, !prof !1
L1173:
  br label %L1175
L1175:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L1174:
  %t15 = getelementptr i8, ptr %t6, i32 0
  store i8 13, ptr %t15
  %t19 = zext i8 10 to i32
  %t20 = icmp sge i32 %t19, 0
  %t21 = icmp sle i32 %t19, 255
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L1177, label %L1176, !prof !1
L1176:
  br label %L1175  ; bound check
L1177:
  %t23 = getelementptr i8, ptr %t6, i32 1
  store i8 10, ptr %t23
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 2, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.35
  %t37 = sext i32 %a1.first to i64
  %t38 = sext i32 %a1.last to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %t43 = icmp slt i64 %t42, 0
  %t44 = select i1 %t43, i64 0, i64 %t42
  call void @llvm.memmove.p0.p0.i64(ptr %t5, ptr %a.data, i64 %t44, i1 false)
  store i1 true, ptr @sparrow__valkey_protocol__element_at_s3526941882.elab  ; Element_At body elaborated
  store i1 true, ptr @sparrow__valkey_protocol__scan_s3792768632.elab  ; Scan body elaborated
  store i1 true, ptr @sparrow__valkey_protocol__header_s4000210170.elab  ; Header body elaborated
  store i1 true, ptr @sparrow__valkey_protocol__append_argument_s3228682939.elab  ; Append_Argument body elaborated
  store i1 true, ptr @sparrow__valkey_protocol.elab  ; Valkey_Protocol body elaborated
  ret void
}


; String constants
@sparrow__valkey_protocol.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__element_at_s3526941882.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__scan_s3792768632.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__header_s4000210170.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__append_argument_s3228682939.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [1 x i8] c"$", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims

@sparrow__encoding__empty = external global ptr

; External Ada subprogram declarations
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64)
; ============================================================
; FUNCTION Ready
  ; [sparrow-valkey.ads:62:4]
; ============================================================
; FUNCTION Is_Connected
  ; [sparrow-valkey.ads:164:4]
; ============================================================
define linkonce_odr i8 @sparrow__valkey__is_connected_s3243197883(ptr nonnull readonly dereferenceable(538) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12346 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.ads:164:73]
  ; RETURN from Is_Connected
  ; apply /= (function)
  %t6 = getelementptr i8, ptr %this_s12346, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Socket
  %t9 = icmp ne i64 %t7, -1
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; FUNCTION Replies_Due
  ; [sparrow-valkey.ads:166:4]
; ============================================================
define linkonce_odr i32 @sparrow__valkey__replies_due_s4181397617(ptr nonnull readonly dereferenceable(538) %p0) inlinehint {
entry:
  %this_s12347 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.ads:166:74]
  ; RETURN from Replies_Due
  %t6 = getelementptr i8, ptr %this_s12347, i64 509  ; field
  %t7 = load i32, ptr %t6  ; .Sent
  ; [sparrow-valkey.ads:166:77]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t9 = getelementptr i8, ptr %this_s12347, i64 508  ; field
  %t10 = load i8, ptr %t9  ; .Building
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L1189, label %L1190  ; IF expression condition
L1189:
  %t12 = add i32 0, 1
  br label %L1191
L1191:
  br label %L1188
L1190:
  %t13 = add i32 0, 0
  br label %L1192
L1192:
  br label %L1188
L1188:
  %t14 = phi i32 [ %t12, %L1191 ], [ %t13, %L1192 ]
  %t16 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t7, i32 %t14)
  %t17 = extractvalue {i32, i1} %t16, 0
  %t18 = extractvalue {i32, i1} %t16, 1
  br i1 %t18, label %L1193, label %L1194, !prof !0
L1193:
  br label %L1195
L1195:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; arithmetic overflow
  unreachable
L1194:
  ret i32 %t17
}


; ============================================================
; FUNCTION Kind
  ; [sparrow-valkey.ads:168:4]
; ============================================================
define linkonce_odr i8 @sparrow__valkey__kind_s3476721760(ptr nonnull readonly dereferenceable(22) %p0) inlinehint nounwind uwtable {
entry:
  %answer_s12348 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.ads:168:63]
  ; RETURN from Kind
  %t6 = getelementptr i8, ptr %answer_s12348, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Kind
  ; bound check omitted: the operands confine the value to Reply_Kind
  ret i8 %t7
}


; ============================================================
; FUNCTION Number
  ; [sparrow-valkey.ads:169:4]
; ============================================================
; FUNCTION Count
  ; [sparrow-valkey.ads:170:4]

; ============================================================
; FUNCTION Server_At
  ; [sparrow-valkey.adb:20:4]
; ============================================================
; FUNCTION Whole (nested)
  ; [sparrow-valkey.adb:38:7]
; ============================================================
; FUNCTION Decoded (nested)
  ; [sparrow-valkey.adb:26:7]
; ============================================================
; FUNCTION Starts (nested)
  ; [sparrow-valkey.adb:23:7]
; ============================================================
; PROCEDURE Fail
  ; [sparrow-valkey.adb:144:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__fail_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %message_s12501 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %name_s12502 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1702, label %L1701, !prof !1  ; stack extent probe
L1701:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1702
L1702:
  %this_s12500 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12501
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:145:7]
  ; CONST Name : {ptr, ptr}
  ; apply To_Str (function)
  %t8 = getelementptr i8, ptr %this_s12500, i64 438  ; field
  %t9 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t8)
  store {ptr, ptr} %t9, ptr %name_s12502  ; the object IS the result
  ; [sparrow-valkey.adb:147:7]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__valkey__close_s3557550934(ptr %this_s12500)
  ; [sparrow-valkey.adb:148:7]
  ; RAISE sparrow__valkey__connection_error
  ; apply To_String (function)
  %t11 = getelementptr [7 x i8], ptr @.str17, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd9, 1
  %t14 = load {ptr, ptr}, ptr %name_s12502
  %t15 = getelementptr [2 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd10, 1
  %t18 = load {ptr, ptr}, ptr %message_s12501
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %a.data.30 = extractvalue {ptr, ptr} %t14, 0
  %a.bounds.31 = extractvalue {ptr, ptr} %fat.17, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %a.data.36 = extractvalue {ptr, ptr} %fat.17, 0
  %a.bounds.37 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %a.data.42 = extractvalue {ptr, ptr} %t18, 0
  %t43 = sext i32 %a1.first to i64
  %t44 = sext i32 %a1.last to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = sext i32 %a1.first.27 to i64
  %t50 = sext i32 %a1.last.29 to i64
  %t51 = sub i64 %t50, %t49
  %t52 = add i64 %t51, 1
  %t53 = icmp sgt i64 %t49, %t50
  %t54 = select i1 %t53, i64 0, i64 %t52
  %t55 = add i64 %t48, %t54
  %t56 = sext i32 %a1.first.33 to i64
  %t57 = sext i32 %a1.last.35 to i64
  %t58 = sub i64 %t57, %t56
  %t59 = add i64 %t58, 1
  %t60 = icmp sgt i64 %t56, %t57
  %t61 = select i1 %t60, i64 0, i64 %t59
  %t62 = add i64 %t55, %t61
  %t63 = sext i32 %a1.first.39 to i64
  %t64 = sext i32 %a1.last.41 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %t69 = add i64 %t62, %t68
  %t70 = icmp eq i64 %t48, 0
  %t71 = select i1 %t70, i32 %a1.first.27, i32 %a1.first  ; result low (null-left → right's low)
  %t72 = icmp eq i64 %t55, 0
  %t73 = select i1 %t72, i32 %a1.first.33, i32 %t71  ; result low (null-left → right's low)
  %t74 = icmp eq i64 %t62, 0
  %t75 = select i1 %t74, i32 %a1.first.39, i32 %t73  ; result low (null-left → right's low)
  %t76 = sext i32 %t75 to i64
  %t77 = add i64 %t76, %t69
  %t78 = sub i64 %t77, 1  ; low + total_len - 1
  %t79 = sext i32 %a1.last.41 to i64
  %t80 = select i1 %t74, i64 %t79, i64 %t78  ; result high (null-left → right's high)
  %t81 = icmp ne i64 %t69, 0
  %t83 = sext i32 2147483647 to i64
  %t84 = icmp sgt i64 %t80, %t83
  %t85 = and i1 %t84, %t81  ; upper-bound check (non-null result)
  br i1 %t85, label %L1703, label %L1704, !prof !0
L1703:
  br label %L1705
L1705:
  %t86 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t86)  ; catenation result upper bound exceeds index subtype
  unreachable
L1704:
  %a.block.bytes = add i64 %t69, 8  ; bounds and elements together
  %a.bounds.88 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.89 = getelementptr i8, ptr %a.bounds.88, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.89, ptr %a.data, i64 %t48, i1 false)
  %t90 = getelementptr i8, ptr %a.data.89, i64 %t48
  call void @llvm.memcpy.p0.p0.i64(ptr %t90, ptr %a.data.30, i64 %t54, i1 false)
  %t91 = add i64 %t48, %t54  ; past operand 2
  %t92 = getelementptr i8, ptr %a.data.89, i64 %t91
  call void @llvm.memcpy.p0.p0.i64(ptr %t92, ptr %a.data.36, i64 %t61, i1 false)
  %t93 = add i64 %t91, %t61  ; past operand 3
  %t94 = getelementptr i8, ptr %a.data.89, i64 %t93
  call void @llvm.memcpy.p0.p0.i64(ptr %t94, ptr %a.data.42, i64 %t68, i1 false)
  %t95 = trunc i64 %t80 to i32
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  store i32 %t75, ptr %a1.first.addr.96
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  store i32 %t95, ptr %a1.last.addr.97
  %fat.data.98 = insertvalue {ptr, ptr} undef, ptr %a.data.89, 0
  %fat.99 = insertvalue {ptr, ptr} %fat.data.98, ptr %a.bounds.88, 1
  %t100 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.99)
  call void @__ada_pend_message({ptr, ptr} %t100)
  %t101 = ptrtoint ptr @__exc.sparrow__valkey__connection_error to i64
  call void @__ada_raise(i64 %t101)  ; raise statement
  unreachable
}


; ============================================================
; PROCEDURE Send_Output
  ; [sparrow-valkey.adb:152:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__send_output_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %sent_bytes_s12505 = alloca i32
  %ss.mark.9 = alloca { ptr, i64, i64 }
  %ss.mark.19 = alloca { ptr, i64, i64 }
  %ss.mark.21 = alloca { ptr, i64, i64 }
  %pending__renamed_addr_s12506 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t61 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %ss.mark.66 = alloca { ptr, i64, i64 }
  %count_s12508 = alloca i32
  %result_s12509 = alloca i8
  %t73 = alloca i32  ; copy-in/copy-out temp
  %t76 = alloca i8  ; copy-in/copy-out temp
  %t98 = alloca i1  ; membership choices
  %ss.mark.183 = alloca { ptr, i64, i64 }
  %count_s12510 = alloca i32
  %failure_s12511 = alloca [5 x i8], align 8  ; record type
  %t197 = alloca i32  ; copy-in/copy-out temp
  %t219 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1707, label %L1706, !prof !1  ; stack extent probe
L1706:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1707
L1707:
  %this_s12504 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:153:7]
  ; VAR Sent_Bytes : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %sent_bytes_s12505
  ; [sparrow-valkey.adb:155:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1708
  ; -- loop header (L1708)
L1708:
  %ss.mark.entry.10 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.10, ptr %ss.mark.9
  ; -- WHILE condition
  %t11 = load i32, ptr %sent_bytes_s12505, !range !10
  %t13 = getelementptr i8, ptr %this_s12504, i64 462  ; field
  %t14 = getelementptr i8, ptr %t13, i64 16  ; field
  %t15 = load i32, ptr %t14  ; .Length
  %t16 = icmp slt i32 %t11, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L1709, label %L1710  ; WHILE cond -> body/exit
  ; -- loop body (L1709)
L1709:
  %ss.mark.entry.20 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.20, ptr %ss.mark.19
  ; [sparrow-valkey.adb:156:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.22 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.22, ptr %ss.mark.21
  %t24 = getelementptr i8, ptr %this_s12504, i64 462  ; field
  %t25 = getelementptr i8, ptr %t24, i64 0  ; field
  %t26 = load {ptr, ptr}, ptr %t25  ; .Data
  %a.data = extractvalue {ptr, ptr} %t26, 0
  %a.bounds = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t33 = icmp eq ptr %a.data, null
  br i1 %t33, label %L1711, label %L1712, !prof !0
L1711:
  br label %L1713
L1713:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t34)  ; access check (null dereference)
  unreachable
L1712:
  %t35 = load i32, ptr %sent_bytes_s12505, !range !10
  %t36 = add i32 0, 1
  %t38 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t35, i32 %t36)
  %t39 = extractvalue {i32, i1} %t38, 0
  %t40 = extractvalue {i32, i1} %t38, 1
  br i1 %t40, label %L1714, label %L1715, !prof !0
L1714:
  br label %L1713  ; arithmetic overflow
L1715:
  %t42 = getelementptr i8, ptr %this_s12504, i64 462  ; field
  %t43 = getelementptr i8, ptr %t42, i64 16  ; field
  %t44 = load i32, ptr %t43  ; .Length
  %t45 = icmp slt i32 %t39, %a1.first
  %t46 = icmp sgt i32 %t39, %a1.last
  %t47 = or i1 %t45, %t46
  %t48 = icmp slt i32 %t44, %a1.first
  %t49 = or i1 %t47, %t48
  %t50 = icmp sgt i32 %t44, %a1.last
  %t51 = or i1 %t49, %t50
  %t52 = icmp sle i32 %t39, %t44
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L1716, label %L1717, !prof !0
L1716:
  br label %L1713  ; slice bound outside array
L1717:
  %t54 = sub i32 %t39, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t54  ; &A (slice'FIRST)
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t39, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t44, ptr %a1.last.addr.58
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t61
  store ptr %t61, ptr %pending__renamed_addr_s12506
  ; [sparrow-valkey.adb:159:13]
  ; IF statement
  ; -- evaluate condition
  %t63 = getelementptr i8, ptr %this_s12504, i64 12  ; field
  %t64 = load i8, ptr %t63  ; .Use_Tls
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L1719, label %L1720  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1719:
  ; [sparrow-valkey.adb:160:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.67 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.67, ptr %ss.mark.66
  ; [sparrow-valkey.adb:161:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:162:19]
  ; VAR Result : i8
  ; [sparrow-valkey.adb:164:19]
  ; CALL Send
  ; apply Send (procedure)
  %t69 = getelementptr i8, ptr %this_s12504, i64 226  ; field
  %t70 = load ptr, ptr %pending__renamed_addr_s12506  ; renamed address
  %fat.71 = load {ptr, ptr}, ptr %t70
  %t74 = load i32, ptr %count_s12508
  store i32 %t74, ptr %t73  ; copy-in
  %t77 = load i8, ptr %result_s12509
  store i8 %t77, ptr %t76  ; copy-in
  call void @sparrow__tls__send_s4091191834(ptr %t69, {ptr, ptr} %fat.71, ptr %t73, ptr %t76)
  %t78 = load i32, ptr %t73  ; copy-out
  %t81 = icmp sge i32 %t78, 0
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L1722, label %L1721, !prof !1
L1721:
  br label %L1713  ; bound check
L1722:
  store i32 %t78, ptr %count_s12508  ; OUT param copy-back
  %t84 = load i8, ptr %t76  ; copy-out
  %t87 = sext i8 %t84 to i32
  %t88 = icmp sge i32 %t87, 0
  %t89 = icmp sle i32 %t87, 4
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L1724, label %L1723, !prof !1
L1723:
  br label %L1713  ; bound check
L1724:
  store i8 %t84, ptr %result_s12509  ; OUT param copy-back
  ; [sparrow-valkey.adb:165:19]
  ; IF statement
  ; -- evaluate condition
  %t91 = load i8, ptr %result_s12509
  %t93 = icmp ne i8 %t91, 0
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L1726, label %L1727  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1726:
  ; [sparrow-valkey.adb:166:22]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:166:35]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t97 = load i8, ptr %result_s12509
  store i1 true, ptr %t98
  %t100 = icmp eq i8 %t97, 1
  %t101 = xor i1 %t100, 1
  %t102 = load i1, ptr %t98
  %t103 = and i1 %t102, %t101
  store i1 %t103, ptr %t98
  %t104 = load i1, ptr %t98
  br i1 %t104, label %L1730, label %L1729  ; try the next choice while none has matched
L1730:
  %t106 = icmp eq i8 %t97, 2
  %t107 = xor i1 %t106, 1
  %t108 = load i1, ptr %t98
  %t109 = and i1 %t108, %t107
  store i1 %t109, ptr %t98
  br label %L1729
L1729:
  %t110 = load i1, ptr %t98
  %t111 = xor i1 %t110, 1
  %t112 = zext i1 %t111 to i8
  %t113 = icmp ne i8 %t112, 0
  br i1 %t113, label %L1731, label %L1732  ; IF expression condition
L1731:
  %t114 = getelementptr [17 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr @.bnd11, 1
  br label %L1733
L1733:
  br label %L1728
L1732:
  %t117 = getelementptr [16 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd12, 1
  ; apply Last_Failure (function)
  %t121 = getelementptr i8, ptr %this_s12504, i64 226  ; field
  %t122 = call {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr %t121)
  %a.bounds.123 = extractvalue {ptr, ptr} %fat.119, 1
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.123, i32 1
  %a1.last.127 = load i32, ptr %a1.last.addr.126
  %a.data.128 = extractvalue {ptr, ptr} %fat.119, 0
  %a.bounds.129 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %a.data.134 = extractvalue {ptr, ptr} %t122, 0
  %t135 = sext i32 %a1.first.125 to i64
  %t136 = sext i32 %a1.last.127 to i64
  %t137 = sub i64 %t136, %t135
  %t138 = add i64 %t137, 1
  %t139 = icmp sgt i64 %t135, %t136
  %t140 = select i1 %t139, i64 0, i64 %t138
  %t141 = sext i32 %a1.first.131 to i64
  %t142 = sext i32 %a1.last.133 to i64
  %t143 = sub i64 %t142, %t141
  %t144 = add i64 %t143, 1
  %t145 = icmp sgt i64 %t141, %t142
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t147 = add i64 %t140, %t146
  %t148 = icmp eq i64 %t140, 0
  %t149 = select i1 %t148, i32 %a1.first.131, i32 %a1.first.125  ; result low (null-left → right's low)
  %t150 = sext i32 %t149 to i64
  %t151 = add i64 %t150, %t147
  %t152 = sub i64 %t151, 1  ; low + total_len - 1
  %t153 = sext i32 %a1.last.133 to i64
  %t154 = select i1 %t148, i64 %t153, i64 %t152  ; result high (null-left → right's high)
  %t155 = icmp ne i64 %t147, 0
  %t157 = sext i32 2147483647 to i64
  %t158 = icmp sgt i64 %t154, %t157
  %t159 = and i1 %t158, %t155  ; upper-bound check (non-null result)
  br i1 %t159, label %L1734, label %L1735, !prof !0
L1734:
  br label %L1713  ; catenation result upper bound exceeds index subtype
L1735:
  %a.block.bytes = add i64 %t147, 8  ; bounds and elements together
  %a.bounds.161 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.162 = getelementptr i8, ptr %a.bounds.161, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.162, ptr %a.data.128, i64 %t140, i1 false)
  %t163 = getelementptr i8, ptr %a.data.162, i64 %t140
  call void @llvm.memcpy.p0.p0.i64(ptr %t163, ptr %a.data.134, i64 %t146, i1 false)
  %t164 = trunc i64 %t154 to i32
  %a1.first.addr.165 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  store i32 %t149, ptr %a1.first.addr.165
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  store i32 %t164, ptr %a1.last.addr.166
  %fat.data.167 = insertvalue {ptr, ptr} undef, ptr %a.data.162, 0
  %fat.168 = insertvalue {ptr, ptr} %fat.data.167, ptr %a.bounds.161, 1
  br label %L1736
L1736:
  br label %L1728
L1728:
  %t169 = phi {ptr, ptr} [ %fat.116, %L1733 ], [ %fat.168, %L1736 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12504, {ptr, ptr} %t169)
  br label %L1725
L1727:
  br label %L1725
  ; -- END IF
L1725:
  ; [sparrow-valkey.adb:169:19]
  ; ASSIGN Sent_Bytes :=
  %t170 = load i32, ptr %sent_bytes_s12505, !range !10
  %t171 = load i32, ptr %count_s12508
  %t173 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t170, i32 %t171)
  %t174 = extractvalue {i32, i1} %t173, 0
  %t175 = extractvalue {i32, i1} %t173, 1
  br i1 %t175, label %L1737, label %L1738, !prof !0
L1737:
  br label %L1713  ; arithmetic overflow
L1738:
  %t179 = icmp sge i32 %t174, 0
  %t180 = icmp sle i32 %t174, 2147483647
  %t181 = and i1 %t179, %t180
  br i1 %t181, label %L1740, label %L1739, !prof !1
L1739:
  br label %L1713  ; bound check
L1740:
  store i32 %t174, ptr %sent_bytes_s12505  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.66
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L1718
L1720:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:172:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.184 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.184, ptr %ss.mark.183
  ; [sparrow-valkey.adb:173:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:174:19]
  ; VAR Failure : ptr
  %t185 = getelementptr i8, ptr %failure_s12511, i64 0
  call void @llvm.memset.p0.i64(ptr %t185, i8 0, i64 5, i1 false)  ; cleared
  %t186 = getelementptr i8, ptr %failure_s12511, i64 0
  %t188 = getelementptr i8, ptr %t186, i64 0  ; Kind default
  store i8 0, ptr %t188
  %t189 = add i32 0, 0
  %t190 = getelementptr i8, ptr %t186, i64 1  ; Code default
  store i32 %t189, ptr %t190
  ; [sparrow-valkey.adb:176:19]
  ; CALL Send
  ; apply Send (procedure)
  %t192 = getelementptr i8, ptr %this_s12504, i64 4  ; field
  %t193 = load i64, ptr %t192  ; .Socket
  %t194 = load ptr, ptr %pending__renamed_addr_s12506  ; renamed address
  %fat.195 = load {ptr, ptr}, ptr %t194
  %t198 = load i32, ptr %count_s12510
  store i32 %t198, ptr %t197  ; copy-in
  call void @sparrow__io__sockets__send_s3252951851(i64 %t193, {ptr, ptr} %fat.195, ptr %t197, ptr %failure_s12511)
  %t200 = load i32, ptr %t197  ; copy-out
  store i32 %t200, ptr %count_s12510  ; OUT param copy-back
  ; [sparrow-valkey.adb:177:19]
  ; IF statement
  ; -- evaluate condition
  %t201 = load i32, ptr %count_s12510
  %t202 = add i32 0, 0
  %t203 = icmp slt i32 %t201, %t202
  %t204 = zext i1 %t203 to i8
  %t205 = icmp ne i8 %t204, 0
  br i1 %t205, label %L1742, label %L1743  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1742:
  ; [sparrow-valkey.adb:178:22]
  ; IF statement
  ; -- evaluate condition
  %t207 = getelementptr i8, ptr %failure_s12511, i64 0  ; field
  %t208 = load i8, ptr %t207  ; .Kind
  %t210 = icmp eq i8 %t208, 2
  %t211 = zext i1 %t210 to i8
  %t212 = icmp ne i8 %t211, 0
  br i1 %t212, label %L1745, label %L1746  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1745:
  ; [sparrow-valkey.adb:179:25]
  ; ASSIGN Count :=
  %t213 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t213, ptr %count_s12510  ; assignment
  br label %L1744
L1746:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:181:25]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:181:38]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t217 = getelementptr i8, ptr %failure_s12511, i64 0  ; field
  %t218 = load i8, ptr %t217  ; .Kind
  store i1 true, ptr %t219
  %t221 = icmp eq i8 %t218, 1
  %t222 = xor i1 %t221, 1
  %t223 = load i1, ptr %t219
  %t224 = and i1 %t223, %t222
  store i1 %t224, ptr %t219
  %t225 = load i1, ptr %t219
  br i1 %t225, label %L1749, label %L1748  ; try the next choice while none has matched
L1749:
  %t227 = icmp eq i8 %t218, 5
  %t228 = xor i1 %t227, 1
  %t229 = load i1, ptr %t219
  %t230 = and i1 %t229, %t228
  store i1 %t230, ptr %t219
  br label %L1748
L1748:
  %t231 = load i1, ptr %t219
  %t232 = xor i1 %t231, 1
  %t233 = zext i1 %t232 to i8
  %t234 = icmp ne i8 %t233, 0
  br i1 %t234, label %L1750, label %L1751  ; IF expression condition
L1750:
  %t235 = getelementptr [17 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.236 = insertvalue {ptr, ptr} undef, ptr %t235, 0
  %fat.237 = insertvalue {ptr, ptr} %fat.data.236, ptr @.bnd13, 1
  br label %L1752
L1752:
  br label %L1747
L1751:
  %t238 = getelementptr [16 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.239 = insertvalue {ptr, ptr} undef, ptr %t238, 0
  %fat.240 = insertvalue {ptr, ptr} %fat.data.239, ptr @.bnd14, 1
  ; apply Message (function)
  %t242 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12511)
  %a.bounds.243 = extractvalue {ptr, ptr} %fat.240, 1
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.243, i32 0
  %a1.first.245 = load i32, ptr %a1.first.addr.244
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.243, i32 1
  %a1.last.247 = load i32, ptr %a1.last.addr.246
  %a.data.248 = extractvalue {ptr, ptr} %fat.240, 0
  %a.bounds.249 = extractvalue {ptr, ptr} %t242, 1
  %a1.first.addr.250 = getelementptr inbounds i32, ptr %a.bounds.249, i32 0
  %a1.first.251 = load i32, ptr %a1.first.addr.250
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.249, i32 1
  %a1.last.253 = load i32, ptr %a1.last.addr.252
  %a.data.254 = extractvalue {ptr, ptr} %t242, 0
  %t255 = sext i32 %a1.first.245 to i64
  %t256 = sext i32 %a1.last.247 to i64
  %t257 = sub i64 %t256, %t255
  %t258 = add i64 %t257, 1
  %t259 = icmp sgt i64 %t255, %t256
  %t260 = select i1 %t259, i64 0, i64 %t258
  %t261 = sext i32 %a1.first.251 to i64
  %t262 = sext i32 %a1.last.253 to i64
  %t263 = sub i64 %t262, %t261
  %t264 = add i64 %t263, 1
  %t265 = icmp sgt i64 %t261, %t262
  %t266 = select i1 %t265, i64 0, i64 %t264
  %t267 = add i64 %t260, %t266
  %t268 = icmp eq i64 %t260, 0
  %t269 = select i1 %t268, i32 %a1.first.251, i32 %a1.first.245  ; result low (null-left → right's low)
  %t270 = sext i32 %t269 to i64
  %t271 = add i64 %t270, %t267
  %t272 = sub i64 %t271, 1  ; low + total_len - 1
  %t273 = sext i32 %a1.last.253 to i64
  %t274 = select i1 %t268, i64 %t273, i64 %t272  ; result high (null-left → right's high)
  %t275 = icmp ne i64 %t267, 0
  %t277 = sext i32 2147483647 to i64
  %t278 = icmp sgt i64 %t274, %t277
  %t279 = and i1 %t278, %t275  ; upper-bound check (non-null result)
  br i1 %t279, label %L1753, label %L1754, !prof !0
L1753:
  br label %L1713  ; catenation result upper bound exceeds index subtype
L1754:
  %a.block.bytes.280 = add i64 %t267, 8  ; bounds and elements together
  %a.bounds.281 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.280)
  %a.data.282 = getelementptr i8, ptr %a.bounds.281, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.282, ptr %a.data.248, i64 %t260, i1 false)
  %t283 = getelementptr i8, ptr %a.data.282, i64 %t260
  call void @llvm.memcpy.p0.p0.i64(ptr %t283, ptr %a.data.254, i64 %t266, i1 false)
  %t284 = trunc i64 %t274 to i32
  %a1.first.addr.285 = getelementptr inbounds i32, ptr %a.bounds.281, i32 0
  store i32 %t269, ptr %a1.first.addr.285
  %a1.last.addr.286 = getelementptr inbounds i32, ptr %a.bounds.281, i32 1
  store i32 %t284, ptr %a1.last.addr.286
  %fat.data.287 = insertvalue {ptr, ptr} undef, ptr %a.data.282, 0
  %fat.288 = insertvalue {ptr, ptr} %fat.data.287, ptr %a.bounds.281, 1
  br label %L1755
L1755:
  br label %L1747
L1747:
  %t289 = phi {ptr, ptr} [ %fat.237, %L1752 ], [ %fat.288, %L1755 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12504, {ptr, ptr} %t289)
  br label %L1744
  ; -- END IF
L1744:
  br label %L1741
L1743:
  br label %L1741
  ; -- END IF
L1741:
  ; [sparrow-valkey.adb:185:19]
  ; ASSIGN Sent_Bytes :=
  %t290 = load i32, ptr %sent_bytes_s12505, !range !10
  %t291 = load i32, ptr %count_s12510
  %t293 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t290, i32 %t291)
  %t294 = extractvalue {i32, i1} %t293, 0
  %t295 = extractvalue {i32, i1} %t293, 1
  br i1 %t295, label %L1756, label %L1757, !prof !0
L1756:
  br label %L1713  ; arithmetic overflow
L1757:
  %t299 = icmp sge i32 %t294, 0
  %t300 = icmp sle i32 %t294, 2147483647
  %t301 = and i1 %t299, %t300
  br i1 %t301, label %L1759, label %L1758, !prof !1
L1758:
  br label %L1713  ; bound check
L1759:
  store i32 %t294, ptr %sent_bytes_s12505  ; assignment
  %ss.mark.held.302 = load { ptr, i64, i64 }, ptr %ss.mark.183
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.302)  ; secondary stack master left
  br label %L1718
  ; -- END IF
L1718:
  %ss.mark.held.303 = load { ptr, i64, i64 }, ptr %ss.mark.21
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.303)  ; secondary stack master left
  %ss.mark.held.304 = load { ptr, i64, i64 }, ptr %ss.mark.19
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.304)  ; secondary stack master left
  %ss.mark.held.305 = load { ptr, i64, i64 }, ptr %ss.mark.9
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.305)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L1708
  ; -- END LOOP (L1710)
L1710:
  %ss.mark.held.306 = load { ptr, i64, i64 }, ptr %ss.mark.9
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.306)  ; secondary stack master left
  ; [sparrow-valkey.adb:190:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t308 = getelementptr i8, ptr %this_s12504, i64 462  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t308)
  %ss.mark.held.309 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.309)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Receive_More
  ; [sparrow-valkey.adb:194:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__receive_more_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.42 = alloca { ptr, i64, i64 }
  %ss.mark.44 = alloca { ptr, i64, i64 }
  %ss.mark.46 = alloca { ptr, i64, i64 }
  %room__renamed_addr_s12514 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t87 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %ss.mark.92 = alloca { ptr, i64, i64 }
  %count_s12516 = alloca i32
  %result_s12517 = alloca i8
  %t98 = alloca i32  ; copy-in/copy-out temp
  %t101 = alloca i8  ; copy-in/copy-out temp
  %ss.mark.183 = alloca { ptr, i64, i64 }
  %count_s12518 = alloca i32
  %failure_s12519 = alloca [5 x i8], align 8  ; record type
  %t196 = alloca i32  ; copy-in/copy-out temp
  %t234 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1761, label %L1760, !prof !1  ; stack extent probe
L1760:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1761
L1761:
  %this_s12513 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:196:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t8 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t12 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t13 = getelementptr i8, ptr %t12, i64 16  ; field
  %t14 = load i32, ptr %t13  ; .Length
  %t16 = getelementptr i8, ptr %this_s12513, i64 534  ; field
  %t17 = load i32, ptr %t16  ; .Taken
  %t19 = sub nsw i32 %t14, %t17  ; wrapping here is erroneous or impossible
  %t20 = icmp sgt i32 16384, %t19
  %t9 = select i1 %t20, i32 16384, i32 %t19  ; 'MAX
  %t23 = icmp sge i32 %t9, 0
  %t24 = icmp sle i32 %t9, 2147483647
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L1763, label %L1762, !prof !1
L1762:
  br label %L1764
L1764:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L1763:
  call void @sparrow__buffers__reserve_s2906297748(ptr %t8, i32 %t9)
  ; [sparrow-valkey.adb:197:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Capacity (function)
  %t28 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t29 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %t28)
  %t31 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t32 = getelementptr i8, ptr %t31, i64 16  ; field
  %t33 = load i32, ptr %t32  ; .Length
  %t34 = icmp eq i32 %t29, %t33
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L1766, label %L1767  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1766:
  ; [sparrow-valkey.adb:198:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t38 = getelementptr [25 x i8], ptr @.str23, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd15, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %fat)
  br label %L1765
L1767:
  br label %L1765
  ; -- END IF
L1765:
  ; [sparrow-valkey.adb:200:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1768
  ; -- loop header (L1768)
L1768:
  %ss.mark.entry.43 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.43, ptr %ss.mark.42
  br label %L1769
  ; -- loop body (L1769)
L1769:
  %ss.mark.entry.45 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.45, ptr %ss.mark.44
  ; [sparrow-valkey.adb:201:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.47 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.47, ptr %ss.mark.46
  %t49 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t50 = getelementptr i8, ptr %t49, i64 0  ; field
  %t51 = load {ptr, ptr}, ptr %t50  ; .Data
  %a.data = extractvalue {ptr, ptr} %t51, 0
  %a.bounds = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t58 = icmp eq ptr %a.data, null
  br i1 %t58, label %L1771, label %L1772, !prof !0
L1771:
  br label %L1764  ; access check (null dereference)
L1772:
  %t60 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t61 = getelementptr i8, ptr %t60, i64 16  ; field
  %t62 = load i32, ptr %t61  ; .Length
  %t63 = add i32 0, 1
  %t65 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t62, i32 %t63)
  %t66 = extractvalue {i32, i1} %t65, 0
  %t67 = extractvalue {i32, i1} %t65, 1
  br i1 %t67, label %L1773, label %L1774, !prof !0
L1773:
  br label %L1764  ; arithmetic overflow
L1774:
  ; apply Capacity (function)
  %t69 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t70 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %t69)
  %t71 = icmp slt i32 %t66, %a1.first
  %t72 = icmp sgt i32 %t66, %a1.last
  %t73 = or i1 %t71, %t72
  %t74 = icmp slt i32 %t70, %a1.first
  %t75 = or i1 %t73, %t74
  %t76 = icmp sgt i32 %t70, %a1.last
  %t77 = or i1 %t75, %t76
  %t78 = icmp sle i32 %t66, %t70
  %t79 = and i1 %t77, %t78
  br i1 %t79, label %L1775, label %L1776, !prof !0
L1775:
  br label %L1764  ; slice bound outside array
L1776:
  %t80 = sub i32 %t66, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t80  ; &A (slice'FIRST)
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t66, ptr %a1.first.addr.83
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t70, ptr %a1.last.addr.84
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.86, ptr %t87
  store ptr %t87, ptr %room__renamed_addr_s12514
  ; [sparrow-valkey.adb:204:13]
  ; IF statement
  ; -- evaluate condition
  %t89 = getelementptr i8, ptr %this_s12513, i64 12  ; field
  %t90 = load i8, ptr %t89  ; .Use_Tls
  %t91 = icmp ne i8 %t90, 0
  br i1 %t91, label %L1778, label %L1779  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1778:
  ; [sparrow-valkey.adb:205:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.93 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.93, ptr %ss.mark.92
  ; [sparrow-valkey.adb:206:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:207:19]
  ; VAR Result : i8
  ; [sparrow-valkey.adb:209:19]
  ; CALL Receive
  ; apply Receive (procedure)
  %t95 = getelementptr i8, ptr %this_s12513, i64 226  ; field
  %t96 = load ptr, ptr %room__renamed_addr_s12514  ; renamed address
  %t99 = load i32, ptr %count_s12516
  store i32 %t99, ptr %t98  ; copy-in
  %t102 = load i8, ptr %result_s12517
  store i8 %t102, ptr %t101  ; copy-in
  call void @sparrow__tls__receive_s4091191834(ptr %t95, ptr %t96, ptr %t98, ptr %t101)
  %t103 = load i32, ptr %t98  ; copy-out
  %t106 = icmp sge i32 %t103, 0
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L1781, label %L1780, !prof !1
L1780:
  br label %L1764  ; bound check
L1781:
  store i32 %t103, ptr %count_s12516  ; OUT param copy-back
  %t109 = load i8, ptr %t101  ; copy-out
  %t112 = sext i8 %t109 to i32
  %t113 = icmp sge i32 %t112, 0
  %t114 = icmp sle i32 %t112, 4
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L1783, label %L1782, !prof !1
L1782:
  br label %L1764  ; bound check
L1783:
  store i8 %t109, ptr %result_s12517  ; OUT param copy-back
  ; [sparrow-valkey.adb:210:19]
  ; CASE statement
  ; -- evaluate selector expression
  %t116 = load i8, ptr %result_s12517
  ; -- dispatch 4 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %t116, label %L1784 [ i8 0, label %L1785 i8 1, label %L1786 i8 2, label %L1786 i8 3, label %L1787 i8 4, label %L1788 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L1785)
L1785:
  ; [sparrow-valkey.adb:212:25]
  ; CALL Extend
  ; apply Extend (procedure)
  %t118 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t119 = load i32, ptr %count_s12516
  call void @sparrow__buffers__extend_s2906297748(ptr %t118, i32 %t119)
  ; [sparrow-valkey.adb:213:25]
  ; RETURN from Receive_More
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
  ; -- alternative #2 body (L1786)
L1786:
  ; [sparrow-valkey.adb:215:25]
  ; CALL Fail
  ; apply Fail (procedure)
  %t122 = getelementptr [29 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.123 = insertvalue {ptr, ptr} undef, ptr %t122, 0
  %fat.124 = insertvalue {ptr, ptr} %fat.data.123, ptr @.bnd16, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %fat.124)
  br label %L1784
  ; -- alternative #3 body (L1787)
L1787:
  ; [sparrow-valkey.adb:217:25]
  ; CALL Fail
  ; apply Fail (procedure)
  %t126 = getelementptr [32 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.127 = insertvalue {ptr, ptr} undef, ptr %t126, 0
  %fat.128 = insertvalue {ptr, ptr} %fat.data.127, ptr @.bnd17, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %fat.128)
  br label %L1784
  ; -- alternative #4 body (L1788)
L1788:
  ; [sparrow-valkey.adb:219:25]
  ; CALL Fail
  ; apply Fail (procedure)
  %t130 = getelementptr [18 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.131 = insertvalue {ptr, ptr} undef, ptr %t130, 0
  %fat.132 = insertvalue {ptr, ptr} %fat.data.131, ptr @.bnd18, 1
  ; apply Last_Failure (function)
  %t134 = getelementptr i8, ptr %this_s12513, i64 226  ; field
  %t135 = call {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr %t134)
  %a.bounds.136 = extractvalue {ptr, ptr} %fat.132, 1
  %a1.first.addr.137 = getelementptr inbounds i32, ptr %a.bounds.136, i32 0
  %a1.first.138 = load i32, ptr %a1.first.addr.137
  %a1.last.addr.139 = getelementptr inbounds i32, ptr %a.bounds.136, i32 1
  %a1.last.140 = load i32, ptr %a1.last.addr.139
  %a.data.141 = extractvalue {ptr, ptr} %fat.132, 0
  %a.bounds.142 = extractvalue {ptr, ptr} %t135, 1
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.144 = load i32, ptr %a1.first.addr.143
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %a.data.147 = extractvalue {ptr, ptr} %t135, 0
  %t148 = sext i32 %a1.first.138 to i64
  %t149 = sext i32 %a1.last.140 to i64
  %t150 = sub i64 %t149, %t148
  %t151 = add i64 %t150, 1
  %t152 = icmp sgt i64 %t148, %t149
  %t153 = select i1 %t152, i64 0, i64 %t151
  %t154 = sext i32 %a1.first.144 to i64
  %t155 = sext i32 %a1.last.146 to i64
  %t156 = sub i64 %t155, %t154
  %t157 = add i64 %t156, 1
  %t158 = icmp sgt i64 %t154, %t155
  %t159 = select i1 %t158, i64 0, i64 %t157
  %t160 = add i64 %t153, %t159
  %t161 = icmp eq i64 %t153, 0
  %t162 = select i1 %t161, i32 %a1.first.144, i32 %a1.first.138  ; result low (null-left → right's low)
  %t163 = sext i32 %t162 to i64
  %t164 = add i64 %t163, %t160
  %t165 = sub i64 %t164, 1  ; low + total_len - 1
  %t166 = sext i32 %a1.last.146 to i64
  %t167 = select i1 %t161, i64 %t166, i64 %t165  ; result high (null-left → right's high)
  %t168 = icmp ne i64 %t160, 0
  %t170 = sext i32 2147483647 to i64
  %t171 = icmp sgt i64 %t167, %t170
  %t172 = and i1 %t171, %t168  ; upper-bound check (non-null result)
  br i1 %t172, label %L1789, label %L1790, !prof !0
L1789:
  br label %L1764  ; catenation result upper bound exceeds index subtype
L1790:
  %a.block.bytes = add i64 %t160, 8  ; bounds and elements together
  %a.bounds.174 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.175 = getelementptr i8, ptr %a.bounds.174, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.175, ptr %a.data.141, i64 %t153, i1 false)
  %t176 = getelementptr i8, ptr %a.data.175, i64 %t153
  call void @llvm.memcpy.p0.p0.i64(ptr %t176, ptr %a.data.147, i64 %t159, i1 false)
  %t177 = trunc i64 %t167 to i32
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds.174, i32 0
  store i32 %t162, ptr %a1.first.addr.178
  %a1.last.addr.179 = getelementptr inbounds i32, ptr %a.bounds.174, i32 1
  store i32 %t177, ptr %a1.last.addr.179
  %fat.data.180 = insertvalue {ptr, ptr} undef, ptr %a.data.175, 0
  %fat.181 = insertvalue {ptr, ptr} %fat.data.180, ptr %a.bounds.174, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %fat.181)
  br label %L1784
  ; -- END CASE (L1784)
L1784:
  %ss.mark.held.182 = load { ptr, i64, i64 }, ptr %ss.mark.92
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.182)  ; secondary stack master left
  br label %L1777
L1779:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:223:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.184 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.184, ptr %ss.mark.183
  ; [sparrow-valkey.adb:224:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:225:19]
  ; VAR Failure : ptr
  %t185 = getelementptr i8, ptr %failure_s12519, i64 0
  call void @llvm.memset.p0.i64(ptr %t185, i8 0, i64 5, i1 false)  ; cleared
  %t186 = getelementptr i8, ptr %failure_s12519, i64 0
  %t188 = getelementptr i8, ptr %t186, i64 0  ; Kind default
  store i8 0, ptr %t188
  %t189 = add i32 0, 0
  %t190 = getelementptr i8, ptr %t186, i64 1  ; Code default
  store i32 %t189, ptr %t190
  ; [sparrow-valkey.adb:227:19]
  ; CALL Receive
  ; apply Receive (procedure)
  %t192 = getelementptr i8, ptr %this_s12513, i64 4  ; field
  %t193 = load i64, ptr %t192  ; .Socket
  %t194 = load ptr, ptr %room__renamed_addr_s12514  ; renamed address
  %t197 = load i32, ptr %count_s12518
  store i32 %t197, ptr %t196  ; copy-in
  call void @sparrow__io__sockets__receive_s3252951851(i64 %t193, ptr %t194, ptr %t196, ptr %failure_s12519)
  %t199 = load i32, ptr %t196  ; copy-out
  store i32 %t199, ptr %count_s12518  ; OUT param copy-back
  ; [sparrow-valkey.adb:228:19]
  ; IF statement
  ; -- evaluate condition
  %t200 = load i32, ptr %count_s12518
  %t201 = add i32 0, 0
  %t202 = icmp sgt i32 %t200, %t201
  %t203 = zext i1 %t202 to i8
  %t204 = icmp ne i8 %t203, 0
  br i1 %t204, label %L1792, label %L1793  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1792:
  ; [sparrow-valkey.adb:229:22]
  ; CALL Extend
  ; apply Extend (procedure)
  %t206 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t207 = load i32, ptr %count_s12518
  %t210 = icmp sge i32 %t207, 0
  %t211 = icmp sle i32 %t207, 2147483647
  %t212 = and i1 %t210, %t211
  br i1 %t212, label %L1795, label %L1794, !prof !1
L1794:
  br label %L1764  ; bound check
L1795:
  call void @sparrow__buffers__extend_s2906297748(ptr %t206, i32 %t207)
  ; [sparrow-valkey.adb:230:22]
  ; RETURN from Receive_More
  %ss.mark.held.213 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.213)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [sparrow-valkey.adb:231:19]
L1793:
  %t214 = load i32, ptr %count_s12518
  %t215 = add i32 0, 0
  %t216 = icmp eq i32 %t214, %t215
  %t217 = zext i1 %t216 to i8
  %t218 = icmp ne i8 %t217, 0
  br i1 %t218, label %L1796, label %L1797  ; ELSIF cond
L1796:
  ; [sparrow-valkey.adb:232:22]
  ; CALL Fail
  ; apply Fail (procedure)
  %t220 = getelementptr [32 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.221 = insertvalue {ptr, ptr} undef, ptr %t220, 0
  %fat.222 = insertvalue {ptr, ptr} %fat.data.221, ptr @.bnd19, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %fat.222)
  br label %L1791

  ; -- ELSIF #2
  ; [sparrow-valkey.adb:233:19]
L1797:
  %t224 = getelementptr i8, ptr %failure_s12519, i64 0  ; field
  %t225 = load i8, ptr %t224  ; .Kind
  %t227 = icmp ne i8 %t225, 2
  %t228 = zext i1 %t227 to i8
  %t229 = icmp ne i8 %t228, 0
  br i1 %t229, label %L1798, label %L1799  ; ELSIF cond
L1798:
  ; [sparrow-valkey.adb:234:22]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:234:35]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t232 = getelementptr i8, ptr %failure_s12519, i64 0  ; field
  %t233 = load i8, ptr %t232  ; .Kind
  store i1 true, ptr %t234
  %t236 = icmp eq i8 %t233, 1
  %t237 = xor i1 %t236, 1
  %t238 = load i1, ptr %t234
  %t239 = and i1 %t238, %t237
  store i1 %t239, ptr %t234
  %t240 = load i1, ptr %t234
  br i1 %t240, label %L1802, label %L1801  ; try the next choice while none has matched
L1802:
  %t242 = icmp eq i8 %t233, 5
  %t243 = xor i1 %t242, 1
  %t244 = load i1, ptr %t234
  %t245 = and i1 %t244, %t243
  store i1 %t245, ptr %t234
  br label %L1801
L1801:
  %t246 = load i1, ptr %t234
  %t247 = xor i1 %t246, 1
  %t248 = zext i1 %t247 to i8
  %t249 = icmp ne i8 %t248, 0
  br i1 %t249, label %L1803, label %L1804  ; IF expression condition
L1803:
  %t250 = getelementptr [29 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.251 = insertvalue {ptr, ptr} undef, ptr %t250, 0
  %fat.252 = insertvalue {ptr, ptr} %fat.data.251, ptr @.bnd20, 1
  br label %L1805
L1805:
  br label %L1800
L1804:
  %t253 = getelementptr [18 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.254 = insertvalue {ptr, ptr} undef, ptr %t253, 0
  %fat.255 = insertvalue {ptr, ptr} %fat.data.254, ptr @.bnd21, 1
  ; apply Message (function)
  %t257 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12519)
  %a.bounds.258 = extractvalue {ptr, ptr} %fat.255, 1
  %a1.first.addr.259 = getelementptr inbounds i32, ptr %a.bounds.258, i32 0
  %a1.first.260 = load i32, ptr %a1.first.addr.259
  %a1.last.addr.261 = getelementptr inbounds i32, ptr %a.bounds.258, i32 1
  %a1.last.262 = load i32, ptr %a1.last.addr.261
  %a.data.263 = extractvalue {ptr, ptr} %fat.255, 0
  %a.bounds.264 = extractvalue {ptr, ptr} %t257, 1
  %a1.first.addr.265 = getelementptr inbounds i32, ptr %a.bounds.264, i32 0
  %a1.first.266 = load i32, ptr %a1.first.addr.265
  %a1.last.addr.267 = getelementptr inbounds i32, ptr %a.bounds.264, i32 1
  %a1.last.268 = load i32, ptr %a1.last.addr.267
  %a.data.269 = extractvalue {ptr, ptr} %t257, 0
  %t270 = sext i32 %a1.first.260 to i64
  %t271 = sext i32 %a1.last.262 to i64
  %t272 = sub i64 %t271, %t270
  %t273 = add i64 %t272, 1
  %t274 = icmp sgt i64 %t270, %t271
  %t275 = select i1 %t274, i64 0, i64 %t273
  %t276 = sext i32 %a1.first.266 to i64
  %t277 = sext i32 %a1.last.268 to i64
  %t278 = sub i64 %t277, %t276
  %t279 = add i64 %t278, 1
  %t280 = icmp sgt i64 %t276, %t277
  %t281 = select i1 %t280, i64 0, i64 %t279
  %t282 = add i64 %t275, %t281
  %t283 = icmp eq i64 %t275, 0
  %t284 = select i1 %t283, i32 %a1.first.266, i32 %a1.first.260  ; result low (null-left → right's low)
  %t285 = sext i32 %t284 to i64
  %t286 = add i64 %t285, %t282
  %t287 = sub i64 %t286, 1  ; low + total_len - 1
  %t288 = sext i32 %a1.last.268 to i64
  %t289 = select i1 %t283, i64 %t288, i64 %t287  ; result high (null-left → right's high)
  %t290 = icmp ne i64 %t282, 0
  %t292 = sext i32 2147483647 to i64
  %t293 = icmp sgt i64 %t289, %t292
  %t294 = and i1 %t293, %t290  ; upper-bound check (non-null result)
  br i1 %t294, label %L1806, label %L1807, !prof !0
L1806:
  br label %L1764  ; catenation result upper bound exceeds index subtype
L1807:
  %a.block.bytes.295 = add i64 %t282, 8  ; bounds and elements together
  %a.bounds.296 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.295)
  %a.data.297 = getelementptr i8, ptr %a.bounds.296, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.297, ptr %a.data.263, i64 %t275, i1 false)
  %t298 = getelementptr i8, ptr %a.data.297, i64 %t275
  call void @llvm.memcpy.p0.p0.i64(ptr %t298, ptr %a.data.269, i64 %t281, i1 false)
  %t299 = trunc i64 %t289 to i32
  %a1.first.addr.300 = getelementptr inbounds i32, ptr %a.bounds.296, i32 0
  store i32 %t284, ptr %a1.first.addr.300
  %a1.last.addr.301 = getelementptr inbounds i32, ptr %a.bounds.296, i32 1
  store i32 %t299, ptr %a1.last.addr.301
  %fat.data.302 = insertvalue {ptr, ptr} undef, ptr %a.data.297, 0
  %fat.303 = insertvalue {ptr, ptr} %fat.data.302, ptr %a.bounds.296, 1
  br label %L1808
L1808:
  br label %L1800
L1800:
  %t304 = phi {ptr, ptr} [ %fat.252, %L1805 ], [ %fat.303, %L1808 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %t304)
  br label %L1791
L1799:
  br label %L1791
  ; -- END IF
L1791:
  %ss.mark.held.305 = load { ptr, i64, i64 }, ptr %ss.mark.183
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.305)  ; secondary stack master left
  br label %L1777
  ; -- END IF
L1777:
  %ss.mark.held.306 = load { ptr, i64, i64 }, ptr %ss.mark.46
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.306)  ; secondary stack master left
  %ss.mark.held.307 = load { ptr, i64, i64 }, ptr %ss.mark.44
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.307)  ; secondary stack master left
  %ss.mark.held.308 = load { ptr, i64, i64 }, ptr %ss.mark.42
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.308)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L1768
  ; -- END LOOP (L1770)
L1770:
  %ss.mark.held.309 = load { ptr, i64, i64 }, ptr %ss.mark.42
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.309)  ; secondary stack master left
  %ss.mark.held.310 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.310)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Connect
  ; [sparrow-valkey.adb:247:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__connect_s2833065568(ptr nonnull noalias dereferenceable(538) %p0, ptr nonnull readonly dereferenceable(109) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %host_s12522 = alloca {ptr, ptr}
  %addresses_s12523 = alloca [8 x [17 x i8]], align 4
  %t12 = alloca i64  ; element index
  %t21 = alloca [16 x i8]  ; array aggregate
  %found_s12524 = alloca i32
  %failure_s12525 = alloca [5 x i8], align 8  ; record type
  %t41 = alloca i32  ; finalization cursor
  %t43 = alloca ptr
  %t48 = alloca i8
  %symbol__component_s12631 = alloca ptr  ; the component this iteration names
  %t49 = alloca i64  ; which component the iteration is at
  %t229 = alloca ptr  ; anonymous object
  store ptr null, ptr %t229
  %t232 = alloca ptr
  %t244 = alloca ptr
  %t254 = alloca ptr
  %t266 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t268 = alloca i32  ; copy-in/copy-out temp
  %address__component_s12528 = alloca ptr  ; the component this iteration names
  %t355 = alloca i64  ; which component the iteration is at
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t401 = alloca i64  ; copy-in/copy-out temp
  %ss.mark.612 = alloca { ptr, i64, i64 }
  %ss.mark.614 = alloca { ptr, i64, i64 }
  %ss.mark.616 = alloca { ptr, i64, i64 }
  %result_s12530 = alloca i8
  %t621 = alloca i8  ; copy-in/copy-out temp
  %t637 = alloca i1  ; membership choices
  %ss.mark.766 = alloca { ptr, i64, i64 }
  %ss.mark.774 = alloca { ptr, i64, i64 }
  %ss.mark.776 = alloca { ptr, i64, i64 }
  %answer_s12531 = alloca [22 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1810, label %L1809, !prof !1  ; stack extent probe
L1809:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1810
L1810:
  %this_s12520 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %where_s12521 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:248:7]
  ; CONST Host : {ptr, ptr}
  ; apply To_Str (function)
  %t8 = getelementptr i8, ptr %where_s12521, i64 0  ; field
  %t9 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t8)
  store {ptr, ptr} %t9, ptr %host_s12522  ; the object IS the result
  ; [sparrow-valkey.adb:249:7]
  ; VAR Addresses : ptr
  %t10 = getelementptr i8, ptr %addresses_s12523, i64 0
  call void @llvm.memset.p0.i64(ptr %t10, i8 0, i64 136, i1 false)  ; defaults
  %t14 = icmp uge i64 0, 8
  br i1 %t14, label %L1814, label %L1811, !prof !5  ; -> loop.exit / loop.init
L1811:
  store i64 0, ptr %t12
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1812
L1812:
  %t16 = load i64, ptr %t12
  %t17 = mul i64 %t16, 17
  %t18 = getelementptr i8, ptr %t10, i64 %t17
  %t20 = getelementptr i8, ptr %t18, i64 0  ; Family default
  store i8 0, ptr %t20
  call void @llvm.memset.p0.i64(ptr %t21, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t24 = icmp ne i32 1, 1
  br i1 %t24, label %L1815, label %L1816, !prof !0
L1815:
  br label %L1817
L1817:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; record component array default does not slide
  unreachable
L1816:
  %t26 = getelementptr i8, ptr %t18, i64 1  ; Raw default
  call void @llvm.memcpy.p0.p0.i64(ptr %t26, ptr %t21, i64 16, i1 false)  ; Raw default memcpy
  br label %L1813
L1813:
  %t29 = add nuw i64 %t16, 1
  store i64 %t29, ptr %t12
  %t30 = icmp ult i64 %t29, 8
  br i1 %t30, label %L1812, label %L1814
L1814:
  ; [sparrow-valkey.adb:250:7]
  ; VAR Found : i32
  ; [sparrow-valkey.adb:251:7]
  ; VAR Failure : ptr
  %t31 = getelementptr i8, ptr %failure_s12525, i64 0
  call void @llvm.memset.p0.i64(ptr %t31, i8 0, i64 5, i1 false)  ; cleared
  %t32 = getelementptr i8, ptr %failure_s12525, i64 0
  %t34 = getelementptr i8, ptr %t32, i64 0  ; Kind default
  store i8 0, ptr %t34
  %t35 = add i32 0, 0
  %t36 = getelementptr i8, ptr %t32, i64 1  ; Code default
  store i32 %t35, ptr %t36
  ; [sparrow-valkey.adb:253:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Connected (function)
  %t38 = call i8 @sparrow__valkey__is_connected_s3243197883(ptr %this_s12520)
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L1819, label %L1820  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1819:
  ; [sparrow-valkey.adb:254:10]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__valkey__close_s3557550934(ptr %this_s12520)
  br label %L1818
L1820:
  br label %L1818
  ; -- END IF
L1818:
  store i32 0, ptr %t41
  %t42 = call ptr @__ada_master_current()
  store ptr %t42, ptr %t43
  br label %L1821
L1823:
  %t44 = load ptr, ptr %t43
  call void @__ada_master_unwind(ptr %t44)
  br label %L1822
L1821:
  ; [sparrow-valkey.adb:256:7]
  ; ASSIGN .Name :=
  %t46 = getelementptr i8, ptr %this_s12520, i64 438  ; field
  ; apply To_Str_Unbound (function)
  ; [sparrow-valkey.adb:257:11]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; [sparrow-valkey.adb:257:15]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t48
  ; [sparrow-valkey.adb:257:15]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t50 = load {ptr, ptr}, ptr %host_s12522
  %a.data = extractvalue {ptr, ptr} %t50, 0
  %a.bounds = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t57 = sext i32 %a1.first to i64
  %t58 = sext i32 %a1.last to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %Symbol.last = sub i64 %t62, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t62, 0
  br i1 %Symbol.none, label %L1831, label %L1828, !prof !5  ; -> loop.exit / loop.init
L1828:
  store i64 0, ptr %t49
  %iteration.mark.66 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1829
L1829:
  %t67 = load i64, ptr %t49
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t67  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12631  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t70 = load ptr, ptr %symbol__component_s12631  ; renamed address
  %t69 = load i8, ptr %t70
  %t71 = add i8 0, 58
  %t72 = icmp eq i8 %t69, %t71
  %t73 = zext i1 %t72 to i8
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L1833, label %L1832  ; the predicate decides / the domain goes on
L1833:
  br label %L1827
L1832:
  br label %L1830
L1830:
  %t75 = icmp eq i64 %t67, %Symbol.last
  br i1 %t75, label %L1831, label %L1834  ; -> loop.exit / loop.inc
L1834:
  %t76 = add nsw i64 %t67, 1
  store i64 %t76, ptr %t49
  br label %L1829
L1831:
  br label %L1826
  ; -- the predicate decided the value before the domain ran out
L1827:
  store i8 1, ptr %t48
  br label %L1826
L1826:
  %t77 = load i8, ptr %t48
  %t78 = icmp ne i8 %t77, 0
  br i1 %t78, label %L1835, label %L1836  ; IF expression condition
L1835:
  %t79 = getelementptr [1 x i8], ptr @.str30, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t79, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd22, 1
  %t82 = load {ptr, ptr}, ptr %host_s12522
  %t83 = getelementptr [1 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.84 = insertvalue {ptr, ptr} undef, ptr %t83, 0
  %fat.85 = insertvalue {ptr, ptr} %fat.data.84, ptr @.bnd23, 1
  %a.bounds.86 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %a.data.91 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.92 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.92, i32 0
  %a1.first.94 = load i32, ptr %a1.first.addr.93
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.92, i32 1
  %a1.last.96 = load i32, ptr %a1.last.addr.95
  %a.data.97 = extractvalue {ptr, ptr} %t82, 0
  %a.bounds.98 = extractvalue {ptr, ptr} %fat.85, 1
  %a1.first.addr.99 = getelementptr inbounds i32, ptr %a.bounds.98, i32 0
  %a1.first.100 = load i32, ptr %a1.first.addr.99
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.98, i32 1
  %a1.last.102 = load i32, ptr %a1.last.addr.101
  %a.data.103 = extractvalue {ptr, ptr} %fat.85, 0
  %t104 = sext i32 %a1.first.88 to i64
  %t105 = sext i32 %a1.last.90 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %t110 = sext i32 %a1.first.94 to i64
  %t111 = sext i32 %a1.last.96 to i64
  %t112 = sub i64 %t111, %t110
  %t113 = add i64 %t112, 1
  %t114 = icmp sgt i64 %t110, %t111
  %t115 = select i1 %t114, i64 0, i64 %t113
  %t116 = add i64 %t109, %t115
  %t117 = sext i32 %a1.first.100 to i64
  %t118 = sext i32 %a1.last.102 to i64
  %t119 = sub i64 %t118, %t117
  %t120 = add i64 %t119, 1
  %t121 = icmp sgt i64 %t117, %t118
  %t122 = select i1 %t121, i64 0, i64 %t120
  %t123 = add i64 %t116, %t122
  %t124 = icmp eq i64 %t109, 0
  %t125 = select i1 %t124, i32 %a1.first.94, i32 %a1.first.88  ; result low (null-left → right's low)
  %t126 = icmp eq i64 %t116, 0
  %t127 = select i1 %t126, i32 %a1.first.100, i32 %t125  ; result low (null-left → right's low)
  %t128 = sext i32 %t127 to i64
  %t129 = add i64 %t128, %t123
  %t130 = sub i64 %t129, 1  ; low + total_len - 1
  %t131 = sext i32 %a1.last.102 to i64
  %t132 = select i1 %t126, i64 %t131, i64 %t130  ; result high (null-left → right's high)
  %t133 = icmp ne i64 %t123, 0
  %t135 = sext i32 2147483647 to i64
  %t136 = icmp sgt i64 %t132, %t135
  %t137 = and i1 %t136, %t133  ; upper-bound check (non-null result)
  br i1 %t137, label %L1837, label %L1838, !prof !0
L1837:
  %t138 = ptrtoint ptr @__exc.constraint_error to i64
  %t139 = inttoptr i64 %t138 to ptr
  store ptr %t139, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t140 = load ptr, ptr @__pending_detail
  store ptr %t140, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1823
L1838:
  %a.block.bytes = add i64 %t123, 8  ; bounds and elements together
  %a.bounds.142 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L1839 unwind label %L1824
L1839:
  %a.data.143 = getelementptr i8, ptr %a.bounds.142, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.143, ptr %a.data.91, i64 %t109, i1 false)
  %t144 = getelementptr i8, ptr %a.data.143, i64 %t109
  call void @llvm.memcpy.p0.p0.i64(ptr %t144, ptr %a.data.97, i64 %t115, i1 false)
  %t145 = add i64 %t109, %t115  ; past operand 2
  %t146 = getelementptr i8, ptr %a.data.143, i64 %t145
  call void @llvm.memcpy.p0.p0.i64(ptr %t146, ptr %a.data.103, i64 %t122, i1 false)
  %t147 = trunc i64 %t132 to i32
  %a1.first.addr.148 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  store i32 %t127, ptr %a1.first.addr.148
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  store i32 %t147, ptr %a1.last.addr.149
  %fat.data.150 = insertvalue {ptr, ptr} undef, ptr %a.data.143, 0
  %fat.151 = insertvalue {ptr, ptr} %fat.data.150, ptr %a.bounds.142, 1
  br label %L1840
L1840:
  br label %L1825
L1836:
  %t152 = load {ptr, ptr}, ptr %host_s12522
  br label %L1841
L1841:
  br label %L1825
L1825:
  %t153 = phi {ptr, ptr} [ %fat.151, %L1840 ], [ %t152, %L1841 ]
  %t154 = getelementptr [1 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.155 = insertvalue {ptr, ptr} undef, ptr %t154, 0
  %fat.156 = insertvalue {ptr, ptr} %fat.data.155, ptr @.bnd24, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t158 = getelementptr i8, ptr %where_s12521, i64 24  ; field
  %t159 = load i32, ptr %t158  ; .Port
  ; bound check omitted: the operands confine the value to Long
  %t160 = sext i32 %t159 to i64
  %t161 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t160)
          to label %L1842 unwind label %L1824
L1842:
  %a.bounds.162 = extractvalue {ptr, ptr} %t153, 1
  %a1.first.addr.163 = getelementptr inbounds i32, ptr %a.bounds.162, i32 0
  %a1.first.164 = load i32, ptr %a1.first.addr.163
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %a.bounds.162, i32 1
  %a1.last.166 = load i32, ptr %a1.last.addr.165
  %a.data.167 = extractvalue {ptr, ptr} %t153, 0
  %a.bounds.168 = extractvalue {ptr, ptr} %fat.156, 1
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  %a1.first.170 = load i32, ptr %a1.first.addr.169
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  %a1.last.172 = load i32, ptr %a1.last.addr.171
  %a.data.173 = extractvalue {ptr, ptr} %fat.156, 0
  %a.bounds.174 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.174, i32 0
  %a1.first.176 = load i32, ptr %a1.first.addr.175
  %a1.last.addr.177 = getelementptr inbounds i32, ptr %a.bounds.174, i32 1
  %a1.last.178 = load i32, ptr %a1.last.addr.177
  %a.data.179 = extractvalue {ptr, ptr} %t161, 0
  %t180 = sext i32 %a1.first.164 to i64
  %t181 = sext i32 %a1.last.166 to i64
  %t182 = sub i64 %t181, %t180
  %t183 = add i64 %t182, 1
  %t184 = icmp sgt i64 %t180, %t181
  %t185 = select i1 %t184, i64 0, i64 %t183
  %t186 = sext i32 %a1.first.170 to i64
  %t187 = sext i32 %a1.last.172 to i64
  %t188 = sub i64 %t187, %t186
  %t189 = add i64 %t188, 1
  %t190 = icmp sgt i64 %t186, %t187
  %t191 = select i1 %t190, i64 0, i64 %t189
  %t192 = add i64 %t185, %t191
  %t193 = sext i32 %a1.first.176 to i64
  %t194 = sext i32 %a1.last.178 to i64
  %t195 = sub i64 %t194, %t193
  %t196 = add i64 %t195, 1
  %t197 = icmp sgt i64 %t193, %t194
  %t198 = select i1 %t197, i64 0, i64 %t196
  %t199 = add i64 %t192, %t198
  %t200 = icmp eq i64 %t185, 0
  %t201 = select i1 %t200, i32 %a1.first.170, i32 %a1.first.164  ; result low (null-left → right's low)
  %t202 = icmp eq i64 %t192, 0
  %t203 = select i1 %t202, i32 %a1.first.176, i32 %t201  ; result low (null-left → right's low)
  %t204 = sext i32 %t203 to i64
  %t205 = add i64 %t204, %t199
  %t206 = sub i64 %t205, 1  ; low + total_len - 1
  %t207 = sext i32 %a1.last.178 to i64
  %t208 = select i1 %t202, i64 %t207, i64 %t206  ; result high (null-left → right's high)
  %t209 = icmp ne i64 %t199, 0
  %t211 = sext i32 2147483647 to i64
  %t212 = icmp sgt i64 %t208, %t211
  %t213 = and i1 %t212, %t209  ; upper-bound check (non-null result)
  br i1 %t213, label %L1843, label %L1844, !prof !0
L1843:
  %t214 = ptrtoint ptr @__exc.constraint_error to i64
  %t215 = inttoptr i64 %t214 to ptr
  store ptr %t215, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t216 = load ptr, ptr @__pending_detail
  store ptr %t216, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1823
L1844:
  %a.block.bytes.217 = add i64 %t199, 8  ; bounds and elements together
  %a.bounds.218 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.217)
          to label %L1845 unwind label %L1824
L1845:
  %a.data.219 = getelementptr i8, ptr %a.bounds.218, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.219, ptr %a.data.167, i64 %t185, i1 false)
  %t220 = getelementptr i8, ptr %a.data.219, i64 %t185
  call void @llvm.memcpy.p0.p0.i64(ptr %t220, ptr %a.data.173, i64 %t191, i1 false)
  %t221 = add i64 %t185, %t191  ; past operand 2
  %t222 = getelementptr i8, ptr %a.data.219, i64 %t221
  call void @llvm.memcpy.p0.p0.i64(ptr %t222, ptr %a.data.179, i64 %t198, i1 false)
  %t223 = trunc i64 %t208 to i32
  %a1.first.addr.224 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  store i32 %t203, ptr %a1.first.addr.224
  %a1.last.addr.225 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  store i32 %t223, ptr %a1.last.addr.225
  %fat.data.226 = insertvalue {ptr, ptr} undef, ptr %a.data.219, 0
  %fat.227 = insertvalue {ptr, ptr} %fat.data.226, ptr %a.bounds.218, 1
  %t228 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.227)
          to label %L1846 unwind label %L1824
L1846:
  store ptr %t228, ptr %t229
  store i32 1, ptr %t41
  %t231 = call ptr @__ada_master_current()
  store ptr %t231, ptr %t232
  br label %L1847
L1849:
  %t233 = load ptr, ptr %t232
  call void @__ada_master_unwind(ptr %t233)
  br label %L1848
L1847:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t46)
          to label %L1851 unwind label %L1850
L1851:
  call void @llvm.memcpy.p0.p0.i64(ptr %t46, ptr %t228, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t46)
          to label %L1852 unwind label %L1850
L1852:
  br label %L1853
L1850:
  %t234 = landingpad { ptr, i32 }
          cleanup
  br label %L1849
L1848:
  store i8 1, ptr @__finalize_failed
  br label %L1853
L1853:
  %t235 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t236 = icmp ne i8 %t235, 0
  br i1 %t236, label %L1854, label %L1855, !prof !0
L1854:
  %t237 = ptrtoint ptr @__exc.program_error to i64
  %t238 = inttoptr i64 %t237 to ptr
  store ptr %t238, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t239 = load ptr, ptr @__pending_detail
  store ptr %t239, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1823
L1855:
  br label %L1856
L1824:
  %t240 = landingpad { ptr, i32 }
          cleanup
  br label %L1823
L1822:
  %t241 = call i64 @__ada_current_exception()
  %t242 = load ptr, ptr @__reported_detail
  %t243 = call ptr @__ada_master_current()
  store ptr %t243, ptr %t244
  br label %L1857
L1859:
  %t245 = load ptr, ptr %t244
  call void @__ada_master_unwind(ptr %t245)
  br label %L1858
L1857:
  br label %L1861
L1861:
  %t246 = load i32, ptr %t41
  switch i32 %t246, label %L1862 [ i32 1, label %L1863 ]
L1863:
  store i32 0, ptr %t41
  %t247 = load ptr, ptr %t229
  %t248 = icmp ne ptr %t247, null
  br i1 %t248, label %L1864, label %L1861
L1864:
  store ptr null, ptr %t229
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t247)
          to label %L1865 unwind label %L1860
L1865:
  br label %L1861
L1860:
  %t249 = landingpad { ptr, i32 }
          cleanup
  br label %L1859
L1858:
  store i8 1, ptr @__finalize_failed
  br label %L1861
L1862:
  %t250 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L1866, label %L1867, !prof !0
L1866:
  br label %L1868
L1868:
  %t252 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t252)  ; a Finalize propagated an exception
  unreachable
L1867:
  store ptr %t242, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t241)  ; propagates after finalization
  unreachable
L1856:
  %t253 = call ptr @__ada_master_current()
  store ptr %t253, ptr %t254
  br label %L1869
L1871:
  %t255 = load ptr, ptr %t254
  call void @__ada_master_unwind(ptr %t255)
  br label %L1870
L1869:
  br label %L1873
L1873:
  %t256 = load i32, ptr %t41
  switch i32 %t256, label %L1874 [ i32 1, label %L1875 ]
L1875:
  store i32 0, ptr %t41
  %t257 = load ptr, ptr %t229
  %t258 = icmp ne ptr %t257, null
  br i1 %t258, label %L1876, label %L1873
L1876:
  store ptr null, ptr %t229
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t257)
          to label %L1877 unwind label %L1872
L1877:
  br label %L1873
L1872:
  %t259 = landingpad { ptr, i32 }
          cleanup
  br label %L1871
L1870:
  store i8 1, ptr @__finalize_failed
  br label %L1873
L1874:
  %t260 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t261 = icmp ne i8 %t260, 0
  br i1 %t261, label %L1878, label %L1879, !prof !0
L1878:
  br label %L1868  ; a Finalize propagated an exception
L1879:
  ; [sparrow-valkey.adb:260:7]
  ; CALL Resolve_All
  ; apply Resolve_All (procedure)
  %t262 = load {ptr, ptr}, ptr %host_s12522
  %fat.data.264 = insertvalue {ptr, ptr} undef, ptr %addresses_s12523, 0
  %fat.265 = insertvalue {ptr, ptr} %fat.data.264, ptr @.bnd25, 1
  store {ptr, ptr} %fat.265, ptr %t266
  %t269 = load i32, ptr %found_s12524
  store i32 %t269, ptr %t268  ; copy-in
  call void @sparrow__io__sockets__resolve_all_s2173208088({ptr, ptr} %t262, ptr %t266, ptr %t268)
  %t270 = load i32, ptr %t268  ; copy-out
  %t273 = icmp sge i32 %t270, 0
  %t274 = icmp sle i32 %t270, 2147483647
  %t275 = and i1 %t273, %t274
  br i1 %t275, label %L1881, label %L1880, !prof !1
L1880:
  br label %L1817  ; bound check
L1881:
  store i32 %t270, ptr %found_s12524  ; OUT param copy-back
  ; [sparrow-valkey.adb:261:7]
  ; IF statement
  ; -- evaluate condition
  %t276 = load i32, ptr %found_s12524
  %t277 = add i32 0, 0
  %t278 = icmp eq i32 %t276, %t277
  %t279 = zext i1 %t278 to i8
  %t280 = icmp ne i8 %t279, 0
  br i1 %t280, label %L1883, label %L1884  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1883:
  ; [sparrow-valkey.adb:262:10]
  ; RAISE sparrow__valkey__connection_error
  ; apply To_String (function)
  %t281 = getelementptr [7 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.282 = insertvalue {ptr, ptr} undef, ptr %t281, 0
  %fat.283 = insertvalue {ptr, ptr} %fat.data.282, ptr @.bnd26, 1
  ; apply To_Str (function)
  %t285 = getelementptr i8, ptr %this_s12520, i64 438  ; field
  %t286 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t285)
  %t287 = getelementptr [32 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.288 = insertvalue {ptr, ptr} undef, ptr %t287, 0
  %fat.289 = insertvalue {ptr, ptr} %fat.data.288, ptr @.bnd27, 1
  %a.bounds.290 = extractvalue {ptr, ptr} %fat.283, 1
  %a1.first.addr.291 = getelementptr inbounds i32, ptr %a.bounds.290, i32 0
  %a1.first.292 = load i32, ptr %a1.first.addr.291
  %a1.last.addr.293 = getelementptr inbounds i32, ptr %a.bounds.290, i32 1
  %a1.last.294 = load i32, ptr %a1.last.addr.293
  %a.data.295 = extractvalue {ptr, ptr} %fat.283, 0
  %a.bounds.296 = extractvalue {ptr, ptr} %t286, 1
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.296, i32 0
  %a1.first.298 = load i32, ptr %a1.first.addr.297
  %a1.last.addr.299 = getelementptr inbounds i32, ptr %a.bounds.296, i32 1
  %a1.last.300 = load i32, ptr %a1.last.addr.299
  %a.data.301 = extractvalue {ptr, ptr} %t286, 0
  %a.bounds.302 = extractvalue {ptr, ptr} %fat.289, 1
  %a1.first.addr.303 = getelementptr inbounds i32, ptr %a.bounds.302, i32 0
  %a1.first.304 = load i32, ptr %a1.first.addr.303
  %a1.last.addr.305 = getelementptr inbounds i32, ptr %a.bounds.302, i32 1
  %a1.last.306 = load i32, ptr %a1.last.addr.305
  %a.data.307 = extractvalue {ptr, ptr} %fat.289, 0
  %t308 = sext i32 %a1.first.292 to i64
  %t309 = sext i32 %a1.last.294 to i64
  %t310 = sub i64 %t309, %t308
  %t311 = add i64 %t310, 1
  %t312 = icmp sgt i64 %t308, %t309
  %t313 = select i1 %t312, i64 0, i64 %t311
  %t314 = sext i32 %a1.first.298 to i64
  %t315 = sext i32 %a1.last.300 to i64
  %t316 = sub i64 %t315, %t314
  %t317 = add i64 %t316, 1
  %t318 = icmp sgt i64 %t314, %t315
  %t319 = select i1 %t318, i64 0, i64 %t317
  %t320 = add i64 %t313, %t319
  %t321 = sext i32 %a1.first.304 to i64
  %t322 = sext i32 %a1.last.306 to i64
  %t323 = sub i64 %t322, %t321
  %t324 = add i64 %t323, 1
  %t325 = icmp sgt i64 %t321, %t322
  %t326 = select i1 %t325, i64 0, i64 %t324
  %t327 = add i64 %t320, %t326
  %t328 = icmp eq i64 %t313, 0
  %t329 = select i1 %t328, i32 %a1.first.298, i32 %a1.first.292  ; result low (null-left → right's low)
  %t330 = icmp eq i64 %t320, 0
  %t331 = select i1 %t330, i32 %a1.first.304, i32 %t329  ; result low (null-left → right's low)
  %t332 = sext i32 %t331 to i64
  %t333 = add i64 %t332, %t327
  %t334 = sub i64 %t333, 1  ; low + total_len - 1
  %t335 = sext i32 %a1.last.306 to i64
  %t336 = select i1 %t330, i64 %t335, i64 %t334  ; result high (null-left → right's high)
  %t337 = icmp ne i64 %t327, 0
  %t339 = sext i32 2147483647 to i64
  %t340 = icmp sgt i64 %t336, %t339
  %t341 = and i1 %t340, %t337  ; upper-bound check (non-null result)
  br i1 %t341, label %L1885, label %L1886, !prof !0
L1885:
  br label %L1817  ; catenation result upper bound exceeds index subtype
L1886:
  %a.block.bytes.342 = add i64 %t327, 8  ; bounds and elements together
  %a.bounds.343 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.342)
  %a.data.344 = getelementptr i8, ptr %a.bounds.343, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.344, ptr %a.data.295, i64 %t313, i1 false)
  %t345 = getelementptr i8, ptr %a.data.344, i64 %t313
  call void @llvm.memcpy.p0.p0.i64(ptr %t345, ptr %a.data.301, i64 %t319, i1 false)
  %t346 = add i64 %t313, %t319  ; past operand 2
  %t347 = getelementptr i8, ptr %a.data.344, i64 %t346
  call void @llvm.memcpy.p0.p0.i64(ptr %t347, ptr %a.data.307, i64 %t326, i1 false)
  %t348 = trunc i64 %t336 to i32
  %a1.first.addr.349 = getelementptr inbounds i32, ptr %a.bounds.343, i32 0
  store i32 %t331, ptr %a1.first.addr.349
  %a1.last.addr.350 = getelementptr inbounds i32, ptr %a.bounds.343, i32 1
  store i32 %t348, ptr %a1.last.addr.350
  %fat.data.351 = insertvalue {ptr, ptr} undef, ptr %a.data.344, 0
  %fat.352 = insertvalue {ptr, ptr} %fat.data.351, ptr %a.bounds.343, 1
  %t353 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.352)
  call void @__ada_pend_message({ptr, ptr} %t353)
  %t354 = ptrtoint ptr @__exc.sparrow__valkey__connection_error to i64
  call void @__ada_raise(i64 %t354)  ; raise statement
  unreachable
L1884:
  br label %L1882
  ; -- END IF
L1882:
  ; [sparrow-valkey.adb:264:7]
  ; FOR Address OF  ... LOOP
  ; -- where the component Address names lives
  ; -- the array, evaluated once
  ; apply Addresses (symbol)
  %t357 = add i32 0, 1
  %t358 = load i32, ptr %found_s12524
  %t361 = icmp slt i32 %t357, 1
  %t362 = icmp sgt i32 %t357, 8
  %t363 = or i1 %t361, %t362
  %t364 = icmp slt i32 %t358, 1
  %t365 = or i1 %t363, %t364
  %t366 = icmp sgt i32 %t358, 8
  %t367 = or i1 %t365, %t366
  %t368 = icmp sle i32 %t357, %t358
  %t369 = and i1 %t367, %t368
  br i1 %t369, label %L1887, label %L1888, !prof !0
L1887:
  br label %L1817  ; slice bound outside array
L1888:
  %t370 = sub i32 %t357, 1
  %slice.data = getelementptr inbounds [17 x i8], ptr %addresses_s12523, i32 %t370  ; &A (slice'FIRST)
  %a1.first.addr.373 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t357, ptr %a1.first.addr.373
  %a1.last.addr.374 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t358, ptr %a1.last.addr.374
  %fat.data.375 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.376 = insertvalue {ptr, ptr} %fat.data.375, ptr %a.bounds.slot, 1
  %a.data.377 = extractvalue {ptr, ptr} %fat.376, 0
  %a.bounds.378 = extractvalue {ptr, ptr} %fat.376, 1
  %a1.first.addr.379 = getelementptr inbounds i32, ptr %a.bounds.378, i32 0
  %a1.first.380 = load i32, ptr %a1.first.addr.379
  %a1.last.addr.381 = getelementptr inbounds i32, ptr %a.bounds.378, i32 1
  %a1.last.382 = load i32, ptr %a1.last.addr.381
  %t383 = sext i32 %a1.first.380 to i64
  %t384 = sext i32 %a1.last.382 to i64
  %t385 = sub i64 %t384, %t383
  %t386 = add i64 %t385, 1
  %t387 = icmp sgt i64 %t383, %t384
  %t388 = select i1 %t387, i64 0, i64 %t386
  %Address.last = sub i64 %t388, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Address.none = icmp sle i64 %t388, 0
  br i1 %Address.none, label %L1892, label %L1889, !prof !5  ; -> loop.exit / loop.init
L1889:
  store i64 0, ptr %t355
  %iteration.mark.392 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1890
L1890:
  %t393 = load i64, ptr %t355
  %a.elt.addr.394 = getelementptr inbounds [17 x i8], ptr %a.data.377, i64 %t393  ; &A (I) (composite component)
  store ptr %a.elt.addr.394, ptr %address__component_s12528  ; the component this iteration names
  ; [sparrow-valkey.adb:265:10]
  ; CALL Connect
  ; apply Connect (procedure)
  %t395 = load ptr, ptr %address__component_s12528  ; renamed address
  %t397 = getelementptr i8, ptr %where_s12521, i64 24  ; field
  %t398 = load i32, ptr %t397  ; .Port
  %t400 = getelementptr i8, ptr %this_s12520, i64 4  ; field
  %t402 = load i64, ptr %t400
  store i64 %t402, ptr %t401  ; copy-in
  ; apply Milliseconds (type conversion)
  %t406 = getelementptr i8, ptr %where_s12521, i64 105  ; field
  %t407 = load i32, ptr %t406  ; .Timeout
  %t408 = add i32 0, 3600000
  %t409 = icmp slt i32 %t407, %t408
  %t404 = select i1 %t409, i32 %t407, i32 %t408  ; 'MIN
  %t410 = sext i32 %t404 to i64
  call void @sparrow__io__sockets__connect_s2480532474(ptr %t395, i32 %t398, ptr %t401, ptr %failure_s12525, i64 %t410)
  %t411 = load i64, ptr %t401  ; copy-out
  %t414 = sext i32 -1 to i64
  %t415 = icmp sge i64 %t411, %t414
  %t416 = icmp sle i64 %t411, 9223372036854775807
  %t417 = and i1 %t415, %t416
  br i1 %t417, label %L1894, label %L1893, !prof !1
L1893:
  br label %L1817  ; bound check
L1894:
  store i64 %t411, ptr %t400  ; OUT param copy-back
  ; [sparrow-valkey.adb:268:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t419 = getelementptr i8, ptr %this_s12520, i64 4  ; field
  %t420 = load i64, ptr %t419  ; .Socket
  %t422 = icmp ne i64 %t420, -1
  %t423 = zext i1 %t422 to i8
  %t424 = icmp ne i8 %t423, 0
  br i1 %t424, label %L1892, label %L1895
L1895:
  br label %L1891
L1891:
  %t425 = icmp eq i64 %t393, %Address.last
  br i1 %t425, label %L1892, label %L1896  ; -> loop.exit / loop.inc
L1896:
  %t426 = add nsw i64 %t393, 1
  store i64 %t426, ptr %t355
  br label %L1890
L1892:
  ; [sparrow-valkey.adb:270:7]
  ; IF statement
  ; -- evaluate condition
  %t428 = getelementptr i8, ptr %this_s12520, i64 4  ; field
  %t429 = load i64, ptr %t428  ; .Socket
  %t431 = icmp eq i64 %t429, -1
  %t432 = zext i1 %t431 to i8
  %t433 = icmp ne i8 %t432, 0
  br i1 %t433, label %L1898, label %L1899  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1898:
  ; [sparrow-valkey.adb:271:10]
  ; RAISE sparrow__valkey__connection_error
  ; apply To_String (function)
  %t434 = getelementptr [7 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.435 = insertvalue {ptr, ptr} undef, ptr %t434, 0
  %fat.436 = insertvalue {ptr, ptr} %fat.data.435, ptr @.bnd28, 1
  ; apply To_Str (function)
  %t438 = getelementptr i8, ptr %this_s12520, i64 438  ; field
  %t439 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t438)
  %t440 = getelementptr [2 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.441 = insertvalue {ptr, ptr} undef, ptr %t440, 0
  %fat.442 = insertvalue {ptr, ptr} %fat.data.441, ptr @.bnd29, 1
  ; apply Message (function)
  %t444 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12525)
  %a.bounds.445 = extractvalue {ptr, ptr} %fat.436, 1
  %a1.first.addr.446 = getelementptr inbounds i32, ptr %a.bounds.445, i32 0
  %a1.first.447 = load i32, ptr %a1.first.addr.446
  %a1.last.addr.448 = getelementptr inbounds i32, ptr %a.bounds.445, i32 1
  %a1.last.449 = load i32, ptr %a1.last.addr.448
  %a.data.450 = extractvalue {ptr, ptr} %fat.436, 0
  %a.bounds.451 = extractvalue {ptr, ptr} %t439, 1
  %a1.first.addr.452 = getelementptr inbounds i32, ptr %a.bounds.451, i32 0
  %a1.first.453 = load i32, ptr %a1.first.addr.452
  %a1.last.addr.454 = getelementptr inbounds i32, ptr %a.bounds.451, i32 1
  %a1.last.455 = load i32, ptr %a1.last.addr.454
  %a.data.456 = extractvalue {ptr, ptr} %t439, 0
  %a.bounds.457 = extractvalue {ptr, ptr} %fat.442, 1
  %a1.first.addr.458 = getelementptr inbounds i32, ptr %a.bounds.457, i32 0
  %a1.first.459 = load i32, ptr %a1.first.addr.458
  %a1.last.addr.460 = getelementptr inbounds i32, ptr %a.bounds.457, i32 1
  %a1.last.461 = load i32, ptr %a1.last.addr.460
  %a.data.462 = extractvalue {ptr, ptr} %fat.442, 0
  %a.bounds.463 = extractvalue {ptr, ptr} %t444, 1
  %a1.first.addr.464 = getelementptr inbounds i32, ptr %a.bounds.463, i32 0
  %a1.first.465 = load i32, ptr %a1.first.addr.464
  %a1.last.addr.466 = getelementptr inbounds i32, ptr %a.bounds.463, i32 1
  %a1.last.467 = load i32, ptr %a1.last.addr.466
  %a.data.468 = extractvalue {ptr, ptr} %t444, 0
  %t469 = sext i32 %a1.first.447 to i64
  %t470 = sext i32 %a1.last.449 to i64
  %t471 = sub i64 %t470, %t469
  %t472 = add i64 %t471, 1
  %t473 = icmp sgt i64 %t469, %t470
  %t474 = select i1 %t473, i64 0, i64 %t472
  %t475 = sext i32 %a1.first.453 to i64
  %t476 = sext i32 %a1.last.455 to i64
  %t477 = sub i64 %t476, %t475
  %t478 = add i64 %t477, 1
  %t479 = icmp sgt i64 %t475, %t476
  %t480 = select i1 %t479, i64 0, i64 %t478
  %t481 = add i64 %t474, %t480
  %t482 = sext i32 %a1.first.459 to i64
  %t483 = sext i32 %a1.last.461 to i64
  %t484 = sub i64 %t483, %t482
  %t485 = add i64 %t484, 1
  %t486 = icmp sgt i64 %t482, %t483
  %t487 = select i1 %t486, i64 0, i64 %t485
  %t488 = add i64 %t481, %t487
  %t489 = sext i32 %a1.first.465 to i64
  %t490 = sext i32 %a1.last.467 to i64
  %t491 = sub i64 %t490, %t489
  %t492 = add i64 %t491, 1
  %t493 = icmp sgt i64 %t489, %t490
  %t494 = select i1 %t493, i64 0, i64 %t492
  %t495 = add i64 %t488, %t494
  %t496 = icmp eq i64 %t474, 0
  %t497 = select i1 %t496, i32 %a1.first.453, i32 %a1.first.447  ; result low (null-left → right's low)
  %t498 = icmp eq i64 %t481, 0
  %t499 = select i1 %t498, i32 %a1.first.459, i32 %t497  ; result low (null-left → right's low)
  %t500 = icmp eq i64 %t488, 0
  %t501 = select i1 %t500, i32 %a1.first.465, i32 %t499  ; result low (null-left → right's low)
  %t502 = sext i32 %t501 to i64
  %t503 = add i64 %t502, %t495
  %t504 = sub i64 %t503, 1  ; low + total_len - 1
  %t505 = sext i32 %a1.last.467 to i64
  %t506 = select i1 %t500, i64 %t505, i64 %t504  ; result high (null-left → right's high)
  %t507 = icmp ne i64 %t495, 0
  %t509 = sext i32 2147483647 to i64
  %t510 = icmp sgt i64 %t506, %t509
  %t511 = and i1 %t510, %t507  ; upper-bound check (non-null result)
  br i1 %t511, label %L1900, label %L1901, !prof !0
L1900:
  br label %L1817  ; catenation result upper bound exceeds index subtype
L1901:
  %a.block.bytes.512 = add i64 %t495, 8  ; bounds and elements together
  %a.bounds.513 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.512)
  %a.data.514 = getelementptr i8, ptr %a.bounds.513, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.514, ptr %a.data.450, i64 %t474, i1 false)
  %t515 = getelementptr i8, ptr %a.data.514, i64 %t474
  call void @llvm.memcpy.p0.p0.i64(ptr %t515, ptr %a.data.456, i64 %t480, i1 false)
  %t516 = add i64 %t474, %t480  ; past operand 2
  %t517 = getelementptr i8, ptr %a.data.514, i64 %t516
  call void @llvm.memcpy.p0.p0.i64(ptr %t517, ptr %a.data.462, i64 %t487, i1 false)
  %t518 = add i64 %t516, %t487  ; past operand 3
  %t519 = getelementptr i8, ptr %a.data.514, i64 %t518
  call void @llvm.memcpy.p0.p0.i64(ptr %t519, ptr %a.data.468, i64 %t494, i1 false)
  %t520 = trunc i64 %t506 to i32
  %a1.first.addr.521 = getelementptr inbounds i32, ptr %a.bounds.513, i32 0
  store i32 %t501, ptr %a1.first.addr.521
  %a1.last.addr.522 = getelementptr inbounds i32, ptr %a.bounds.513, i32 1
  store i32 %t520, ptr %a1.last.addr.522
  %fat.data.523 = insertvalue {ptr, ptr} undef, ptr %a.data.514, 0
  %fat.524 = insertvalue {ptr, ptr} %fat.data.523, ptr %a.bounds.513, 1
  %t525 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.524)
  call void @__ada_pend_message({ptr, ptr} %t525)
  %t526 = ptrtoint ptr @__exc.sparrow__valkey__connection_error to i64
  call void @__ada_raise(i64 %t526)  ; raise statement
  unreachable
L1899:
  br label %L1897
  ; -- END IF
L1897:
  ; [sparrow-valkey.adb:274:7]
  ; ASSIGN .Use_Tls :=
  %t528 = getelementptr i8, ptr %this_s12520, i64 12  ; field
  %t530 = getelementptr i8, ptr %where_s12521, i64 80  ; field
  %t531 = load i8, ptr %t530  ; .Use_Tls
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t531, ptr %t528  ; assignment
  ; [sparrow-valkey.adb:275:7]
  ; IF statement
  ; -- evaluate condition
  %t533 = getelementptr i8, ptr %where_s12521, i64 80  ; field
  %t534 = load i8, ptr %t533  ; .Use_Tls
  %t535 = icmp ne i8 %t534, 0
  br i1 %t535, label %L1903, label %L1904  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1903:
  ; [sparrow-valkey.adb:276:10]
  ; CALL Open_Client
  ; apply Open_Client (procedure)
  %t537 = getelementptr i8, ptr %this_s12520, i64 13  ; field
  ; apply To_Str (function)
  %t539 = getelementptr i8, ptr %where_s12521, i64 81  ; field
  %t540 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t539)
  call void @sparrow__tls__open_client_s2706797692(ptr %t537, i8 0, {ptr, ptr} %t540, i8 0)
  ; [sparrow-valkey.adb:277:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t544 = getelementptr i8, ptr %this_s12520, i64 13  ; field
  %t545 = call i8 @sparrow__tls__is_open_s3542379335(ptr %t544)
  %t547 = icmp ne i8 %t545, 0
  %t548 = xor i1 %t547, 1
  %t546 = zext i1 %t548 to i8
  %t549 = icmp ne i8 %t546, 0
  br i1 %t549, label %L1906, label %L1907  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1906:
  ; [sparrow-valkey.adb:278:13]
  ; CALL Fail
  ; apply Fail (procedure)
  %t551 = getelementptr [5 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.552 = insertvalue {ptr, ptr} undef, ptr %t551, 0
  %fat.553 = insertvalue {ptr, ptr} %fat.data.552, ptr @.bnd30, 1
  ; apply Last_Failure (function)
  %t555 = getelementptr i8, ptr %this_s12520, i64 13  ; field
  %t556 = call {ptr, ptr} @sparrow__tls__last_failure_s3926599230(ptr %t555)
  %a.bounds.557 = extractvalue {ptr, ptr} %fat.553, 1
  %a1.first.addr.558 = getelementptr inbounds i32, ptr %a.bounds.557, i32 0
  %a1.first.559 = load i32, ptr %a1.first.addr.558
  %a1.last.addr.560 = getelementptr inbounds i32, ptr %a.bounds.557, i32 1
  %a1.last.561 = load i32, ptr %a1.last.addr.560
  %a.data.562 = extractvalue {ptr, ptr} %fat.553, 0
  %a.bounds.563 = extractvalue {ptr, ptr} %t556, 1
  %a1.first.addr.564 = getelementptr inbounds i32, ptr %a.bounds.563, i32 0
  %a1.first.565 = load i32, ptr %a1.first.addr.564
  %a1.last.addr.566 = getelementptr inbounds i32, ptr %a.bounds.563, i32 1
  %a1.last.567 = load i32, ptr %a1.last.addr.566
  %a.data.568 = extractvalue {ptr, ptr} %t556, 0
  %t569 = sext i32 %a1.first.559 to i64
  %t570 = sext i32 %a1.last.561 to i64
  %t571 = sub i64 %t570, %t569
  %t572 = add i64 %t571, 1
  %t573 = icmp sgt i64 %t569, %t570
  %t574 = select i1 %t573, i64 0, i64 %t572
  %t575 = sext i32 %a1.first.565 to i64
  %t576 = sext i32 %a1.last.567 to i64
  %t577 = sub i64 %t576, %t575
  %t578 = add i64 %t577, 1
  %t579 = icmp sgt i64 %t575, %t576
  %t580 = select i1 %t579, i64 0, i64 %t578
  %t581 = add i64 %t574, %t580
  %t582 = icmp eq i64 %t574, 0
  %t583 = select i1 %t582, i32 %a1.first.565, i32 %a1.first.559  ; result low (null-left → right's low)
  %t584 = sext i32 %t583 to i64
  %t585 = add i64 %t584, %t581
  %t586 = sub i64 %t585, 1  ; low + total_len - 1
  %t587 = sext i32 %a1.last.567 to i64
  %t588 = select i1 %t582, i64 %t587, i64 %t586  ; result high (null-left → right's high)
  %t589 = icmp ne i64 %t581, 0
  %t591 = sext i32 2147483647 to i64
  %t592 = icmp sgt i64 %t588, %t591
  %t593 = and i1 %t592, %t589  ; upper-bound check (non-null result)
  br i1 %t593, label %L1908, label %L1909, !prof !0
L1908:
  br label %L1817  ; catenation result upper bound exceeds index subtype
L1909:
  %a.block.bytes.594 = add i64 %t581, 8  ; bounds and elements together
  %a.bounds.595 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.594)
  %a.data.596 = getelementptr i8, ptr %a.bounds.595, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.596, ptr %a.data.562, i64 %t574, i1 false)
  %t597 = getelementptr i8, ptr %a.data.596, i64 %t574
  call void @llvm.memcpy.p0.p0.i64(ptr %t597, ptr %a.data.568, i64 %t580, i1 false)
  %t598 = trunc i64 %t588 to i32
  %a1.first.addr.599 = getelementptr inbounds i32, ptr %a.bounds.595, i32 0
  store i32 %t583, ptr %a1.first.addr.599
  %a1.last.addr.600 = getelementptr inbounds i32, ptr %a.bounds.595, i32 1
  store i32 %t598, ptr %a1.last.addr.600
  %fat.data.601 = insertvalue {ptr, ptr} undef, ptr %a.data.596, 0
  %fat.602 = insertvalue {ptr, ptr} %fat.data.601, ptr %a.bounds.595, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12520, {ptr, ptr} %fat.602)
  br label %L1905
L1907:
  br label %L1905
  ; -- END IF
L1905:
  ; [sparrow-valkey.adb:280:10]
  ; CALL Start_Client
  ; apply Start_Client (procedure)
  %t604 = getelementptr i8, ptr %this_s12520, i64 226  ; field
  %t606 = getelementptr i8, ptr %this_s12520, i64 13  ; field
  ; apply Socket_Handle (type conversion)
  %t608 = getelementptr i8, ptr %this_s12520, i64 4  ; field
  %t609 = load i64, ptr %t608  ; .Socket
  ; bound check omitted: the operands confine the value to Socket_Handle
  %t610 = load {ptr, ptr}, ptr %host_s12522
  call void @sparrow__tls__start_client_s3993820098(ptr %t604, ptr %t606, i64 %t609, {ptr, ptr} %t610)
  ; [sparrow-valkey.adb:281:10]
  ; LOOP (anonymous)
  %iteration.mark.611 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1910
  ; -- loop header (L1910)
L1910:
  %ss.mark.entry.613 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.613, ptr %ss.mark.612
  br label %L1911
  ; -- loop body (L1911)
L1911:
  %ss.mark.entry.615 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.615, ptr %ss.mark.614
  ; [sparrow-valkey.adb:282:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.617 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.617, ptr %ss.mark.616
  ; [sparrow-valkey.adb:283:16]
  ; VAR Result : i8
  ; [sparrow-valkey.adb:285:16]
  ; CALL Handshake
  ; apply Handshake (procedure)
  %t619 = getelementptr i8, ptr %this_s12520, i64 226  ; field
  %t622 = load i8, ptr %result_s12530
  store i8 %t622, ptr %t621  ; copy-in
  call void @sparrow__tls__handshake_s2909406275(ptr %t619, ptr %t621)
  %t623 = load i8, ptr %t621  ; copy-out
  %t626 = sext i8 %t623 to i32
  %t627 = icmp sge i32 %t626, 0
  %t628 = icmp sle i32 %t626, 4
  %t629 = and i1 %t627, %t628
  br i1 %t629, label %L1914, label %L1913, !prof !1
L1913:
  br label %L1817  ; bound check
L1914:
  store i8 %t623, ptr %result_s12530  ; OUT param copy-back
  ; [sparrow-valkey.adb:286:16]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t630 = load i8, ptr %result_s12530
  %t632 = icmp eq i8 %t630, 0
  %t633 = zext i1 %t632 to i8
  %t634 = icmp ne i8 %t633, 0
  br i1 %t634, label %L1916, label %L1915
L1916:
  br label %L1912
L1915:
  ; [sparrow-valkey.adb:287:16]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:287:29]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t636 = load i8, ptr %result_s12530
  store i1 true, ptr %t637
  %t639 = icmp eq i8 %t636, 1
  %t640 = xor i1 %t639, 1
  %t641 = load i1, ptr %t637
  %t642 = and i1 %t641, %t640
  store i1 %t642, ptr %t637
  %t643 = load i1, ptr %t637
  br i1 %t643, label %L1919, label %L1918  ; try the next choice while none has matched
L1919:
  %t645 = icmp eq i8 %t636, 2
  %t646 = xor i1 %t645, 1
  %t647 = load i1, ptr %t637
  %t648 = and i1 %t647, %t646
  store i1 %t648, ptr %t637
  br label %L1918
L1918:
  %t649 = load i1, ptr %t637
  %t650 = xor i1 %t649, 1
  %t651 = zext i1 %t650 to i8
  %t652 = icmp ne i8 %t651, 0
  br i1 %t652, label %L1920, label %L1921  ; IF expression condition
L1920:
  %t653 = getelementptr [30 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.654 = insertvalue {ptr, ptr} undef, ptr %t653, 0
  %fat.655 = insertvalue {ptr, ptr} %fat.data.654, ptr @.bnd31, 1
  br label %L1922
L1922:
  br label %L1917
L1921:
  %t656 = getelementptr [5 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.657 = insertvalue {ptr, ptr} undef, ptr %t656, 0
  %fat.658 = insertvalue {ptr, ptr} %fat.data.657, ptr @.bnd32, 1
  ; apply Last_Failure (function)
  %t660 = getelementptr i8, ptr %this_s12520, i64 226  ; field
  %t661 = call {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr %t660)
  %a.bounds.662 = extractvalue {ptr, ptr} %fat.658, 1
  %a1.first.addr.663 = getelementptr inbounds i32, ptr %a.bounds.662, i32 0
  %a1.first.664 = load i32, ptr %a1.first.addr.663
  %a1.last.addr.665 = getelementptr inbounds i32, ptr %a.bounds.662, i32 1
  %a1.last.666 = load i32, ptr %a1.last.addr.665
  %a.data.667 = extractvalue {ptr, ptr} %fat.658, 0
  %a.bounds.668 = extractvalue {ptr, ptr} %t661, 1
  %a1.first.addr.669 = getelementptr inbounds i32, ptr %a.bounds.668, i32 0
  %a1.first.670 = load i32, ptr %a1.first.addr.669
  %a1.last.addr.671 = getelementptr inbounds i32, ptr %a.bounds.668, i32 1
  %a1.last.672 = load i32, ptr %a1.last.addr.671
  %a.data.673 = extractvalue {ptr, ptr} %t661, 0
  %t674 = sext i32 %a1.first.664 to i64
  %t675 = sext i32 %a1.last.666 to i64
  %t676 = sub i64 %t675, %t674
  %t677 = add i64 %t676, 1
  %t678 = icmp sgt i64 %t674, %t675
  %t679 = select i1 %t678, i64 0, i64 %t677
  %t680 = sext i32 %a1.first.670 to i64
  %t681 = sext i32 %a1.last.672 to i64
  %t682 = sub i64 %t681, %t680
  %t683 = add i64 %t682, 1
  %t684 = icmp sgt i64 %t680, %t681
  %t685 = select i1 %t684, i64 0, i64 %t683
  %t686 = add i64 %t679, %t685
  %t687 = icmp eq i64 %t679, 0
  %t688 = select i1 %t687, i32 %a1.first.670, i32 %a1.first.664  ; result low (null-left → right's low)
  %t689 = sext i32 %t688 to i64
  %t690 = add i64 %t689, %t686
  %t691 = sub i64 %t690, 1  ; low + total_len - 1
  %t692 = sext i32 %a1.last.672 to i64
  %t693 = select i1 %t687, i64 %t692, i64 %t691  ; result high (null-left → right's high)
  %t694 = icmp ne i64 %t686, 0
  %t696 = sext i32 2147483647 to i64
  %t697 = icmp sgt i64 %t693, %t696
  %t698 = and i1 %t697, %t694  ; upper-bound check (non-null result)
  br i1 %t698, label %L1923, label %L1924, !prof !0
L1923:
  br label %L1817  ; catenation result upper bound exceeds index subtype
L1924:
  %a.block.bytes.699 = add i64 %t686, 8  ; bounds and elements together
  %a.bounds.700 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.699)
  %a.data.701 = getelementptr i8, ptr %a.bounds.700, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.701, ptr %a.data.667, i64 %t679, i1 false)
  %t702 = getelementptr i8, ptr %a.data.701, i64 %t679
  call void @llvm.memcpy.p0.p0.i64(ptr %t702, ptr %a.data.673, i64 %t685, i1 false)
  %t703 = trunc i64 %t693 to i32
  %a1.first.addr.704 = getelementptr inbounds i32, ptr %a.bounds.700, i32 0
  store i32 %t688, ptr %a1.first.addr.704
  %a1.last.addr.705 = getelementptr inbounds i32, ptr %a.bounds.700, i32 1
  store i32 %t703, ptr %a1.last.addr.705
  %fat.data.706 = insertvalue {ptr, ptr} undef, ptr %a.data.701, 0
  %fat.707 = insertvalue {ptr, ptr} %fat.data.706, ptr %a.bounds.700, 1
  br label %L1925
L1925:
  br label %L1917
L1917:
  %t708 = phi {ptr, ptr} [ %fat.655, %L1922 ], [ %fat.707, %L1925 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12520, {ptr, ptr} %t708)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.616
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.710 = load { ptr, i64, i64 }, ptr %ss.mark.614
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.710)  ; secondary stack master left
  %ss.mark.held.711 = load { ptr, i64, i64 }, ptr %ss.mark.612
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.711)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L1910
  ; -- END LOOP (L1912)
L1912:
  %ss.mark.held.712 = load { ptr, i64, i64 }, ptr %ss.mark.612
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.712)  ; secondary stack master left
  br label %L1902
L1904:
  br label %L1902
  ; -- END IF
L1902:
  ; [sparrow-valkey.adb:293:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t714 = getelementptr i8, ptr %where_s12521, i64 52  ; field
  %t715 = call i32 @sparrow__strings__length_s4131204560(ptr %t714)
  %t716 = add i32 0, 0
  %t717 = icmp sgt i32 %t715, %t716
  %t718 = zext i1 %t717 to i8
  %t719 = icmp ne i8 %t718, 0
  br i1 %t719, label %L1927, label %L1928  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1927:
  ; [sparrow-valkey.adb:294:10]
  ; CALL Start
  ; apply Start (procedure)
  %t721 = getelementptr [4 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.722 = insertvalue {ptr, ptr} undef, ptr %t721, 0
  %fat.723 = insertvalue {ptr, ptr} %fat.data.722, ptr @.bnd33, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12520, {ptr, ptr} %fat.723)
  ; [sparrow-valkey.adb:295:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t725 = getelementptr i8, ptr %where_s12521, i64 28  ; field
  %t726 = call i32 @sparrow__strings__length_s4131204560(ptr %t725)
  %t727 = add i32 0, 0
  %t728 = icmp sgt i32 %t726, %t727
  %t729 = zext i1 %t728 to i8
  %t730 = icmp ne i8 %t729, 0
  br i1 %t730, label %L1930, label %L1931  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1930:
  ; [sparrow-valkey.adb:296:13]
  ; CALL Add
  ; apply Add (procedure)
  ; apply To_Str (function)
  %t733 = getelementptr i8, ptr %where_s12521, i64 28  ; field
  %t734 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t733)
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12520, {ptr, ptr} %t734)
  br label %L1929
L1931:
  br label %L1929
  ; -- END IF
L1929:
  ; [sparrow-valkey.adb:298:10]
  ; CALL Add
  ; apply Add (procedure)
  ; apply To_Str (function)
  %t737 = getelementptr i8, ptr %where_s12521, i64 52  ; field
  %t738 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t737)
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12520, {ptr, ptr} %t738)
  br label %L1926
L1928:
  br label %L1926
  ; -- END IF
L1926:
  ; [sparrow-valkey.adb:300:7]
  ; IF statement
  ; -- evaluate condition
  %t740 = getelementptr i8, ptr %where_s12521, i64 76  ; field
  %t741 = load i32, ptr %t740  ; .Database
  %t742 = add i32 0, 0
  %t743 = icmp ne i32 %t741, %t742
  %t744 = zext i1 %t743 to i8
  %t745 = icmp ne i8 %t744, 0
  br i1 %t745, label %L1933, label %L1934  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1933:
  ; [sparrow-valkey.adb:301:10]
  ; CALL Start
  ; apply Start (procedure)
  %t747 = getelementptr [6 x i8], ptr @.str41, i64 0, i64 0
  %fat.data.748 = insertvalue {ptr, ptr} undef, ptr %t747, 0
  %fat.749 = insertvalue {ptr, ptr} %fat.data.748, ptr @.bnd34, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12520, {ptr, ptr} %fat.749)
  ; [sparrow-valkey.adb:302:10]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Long (type conversion)
  %t752 = getelementptr i8, ptr %where_s12521, i64 76  ; field
  %t753 = load i32, ptr %t752  ; .Database
  ; bound check omitted: the operands confine the value to Long
  %t754 = sext i32 %t753 to i64
  call void @sparrow__valkey__add_s2330552799(ptr %this_s12520, i64 %t754)
  br label %L1932
L1934:
  br label %L1932
  ; -- END IF
L1932:
  ; [sparrow-valkey.adb:304:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Replies_Due (function)
  %t756 = call i32 @sparrow__valkey__replies_due_s4181397617(ptr %this_s12520)
  %t757 = add i32 0, 0
  %t758 = icmp eq i32 %t756, %t757
  %t759 = zext i1 %t758 to i8
  %t760 = icmp ne i8 %t759, 0
  br i1 %t760, label %L1936, label %L1937  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1936:
  ; [sparrow-valkey.adb:305:10]
  ; CALL Start
  ; apply Start (procedure)
  %t762 = getelementptr [4 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.763 = insertvalue {ptr, ptr} undef, ptr %t762, 0
  %fat.764 = insertvalue {ptr, ptr} %fat.data.763, ptr @.bnd35, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12520, {ptr, ptr} %fat.764)
  br label %L1935
L1937:
  br label %L1935
  ; -- END IF
L1935:
  ; [sparrow-valkey.adb:307:7]
  ; LOOP (anonymous)
  %iteration.mark.765 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1938
  ; -- loop header (L1938)
L1938:
  %ss.mark.entry.767 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.767, ptr %ss.mark.766
  ; -- WHILE condition
  ; apply Replies_Due (function)
  %t769 = call i32 @sparrow__valkey__replies_due_s4181397617(ptr %this_s12520)
  %t770 = add i32 0, 0
  %t771 = icmp sgt i32 %t769, %t770
  %t772 = zext i1 %t771 to i8
  %t773 = icmp ne i8 %t772, 0
  br i1 %t773, label %L1939, label %L1940  ; WHILE cond -> body/exit
  ; -- loop body (L1939)
L1939:
  %ss.mark.entry.775 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.775, ptr %ss.mark.774
  ; [sparrow-valkey.adb:308:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.777 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.777, ptr %ss.mark.776
  ; [sparrow-valkey.adb:309:13]
  ; VAR Answer : ptr
  %t778 = getelementptr i8, ptr %answer_s12531, i64 0
  call void @llvm.memset.p0.i64(ptr %t778, i8 0, i64 22, i1 false)  ; cleared
  %t779 = getelementptr i8, ptr %answer_s12531, i64 0
  %t781 = getelementptr i8, ptr %t779, i64 0  ; Kind default
  store i8 4, ptr %t781
  %t782 = getelementptr i8, ptr %t779, i64 1  ; Item
  %t784 = getelementptr i8, ptr %t782, i64 0  ; Kind default
  store i8 6, ptr %t784
  %t785 = add i32 0, 0
  %t786 = getelementptr i8, ptr %t782, i64 9  ; Number default
  %t787 = sext i32 %t785 to i64
  store i64 %t787, ptr %t786
  %t788 = add i32 0, 1
  %t791 = icmp sge i32 %t788, 1
  %t792 = icmp sle i32 %t788, 2147483647
  %t793 = and i1 %t791, %t792
  br i1 %t793, label %L1942, label %L1941, !prof !1
L1941:
  br label %L1817  ; bound check
L1942:
  %t794 = getelementptr i8, ptr %t782, i64 17  ; Next default
  store i32 %t788, ptr %t794
  %t795 = getelementptr i8, ptr %t782, i64 1  ; Text
  %t796 = add i32 0, 1
  %t799 = icmp sge i32 %t796, 1
  %t800 = icmp sle i32 %t796, 2147483647
  %t801 = and i1 %t799, %t800
  br i1 %t801, label %L1944, label %L1943, !prof !1
L1943:
  br label %L1817  ; bound check
L1944:
  %t802 = getelementptr i8, ptr %t795, i64 0  ; First default
  store i32 %t796, ptr %t802
  %t803 = add i32 0, 0
  %t806 = icmp sge i32 %t803, 0
  %t807 = icmp sle i32 %t803, 2147483647
  %t808 = and i1 %t806, %t807
  br i1 %t808, label %L1946, label %L1945, !prof !1
L1945:
  br label %L1817  ; bound check
L1946:
  %t809 = getelementptr i8, ptr %t795, i64 4  ; Last default
  store i32 %t803, ptr %t809
  ; [sparrow-valkey.adb:311:13]
  ; CALL Read_Reply
  ; apply Read_Reply (procedure)
  call void @sparrow__valkey__read_reply_s3166641221(ptr %this_s12520, ptr %answer_s12531)
  ; [sparrow-valkey.adb:312:13]
  ; IF statement
  ; -- evaluate condition
  %t813 = getelementptr i8, ptr %answer_s12531, i64 0  ; field
  %t814 = load i8, ptr %t813  ; .Kind
  %t816 = icmp eq i8 %t814, 1
  %t817 = zext i1 %t816 to i8
  %t818 = icmp ne i8 %t817, 0
  br i1 %t818, label %L1948, label %L1949  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1948:
  ; [sparrow-valkey.adb:313:16]
  ; CALL Fail
  ; apply Fail (procedure)
  ; apply Text (function)
  %t822 = call {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr %this_s12520, ptr %answer_s12531)
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12520, {ptr, ptr} %t822)
  br label %L1947
L1949:
  br label %L1947
  ; -- END IF
L1947:
  %ss.mark.held.823 = load { ptr, i64, i64 }, ptr %ss.mark.776
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.823)  ; secondary stack master left
  %ss.mark.held.824 = load { ptr, i64, i64 }, ptr %ss.mark.774
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.824)  ; secondary stack master left
  %ss.mark.held.825 = load { ptr, i64, i64 }, ptr %ss.mark.766
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.825)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L1938
  ; -- END LOOP (L1940)
L1940:
  %ss.mark.held.826 = load { ptr, i64, i64 }, ptr %ss.mark.766
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.826)  ; secondary stack master left
  %ss.mark.held.827 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.827)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-valkey.adb:323:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__close_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ignored_s12533 = alloca i8
  %t12 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1951, label %L1950, !prof !1  ; stack extent probe
L1950:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1951
L1951:
  %this_s12532 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:325:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Active (function)
  %t6 = getelementptr i8, ptr %this_s12532, i64 226  ; field
  %t7 = call i8 @sparrow__tls__is_active_s2251480440(ptr %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L1953, label %L1954  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1953:
  ; [sparrow-valkey.adb:326:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-valkey.adb:327:13]
  ; VAR Ignored : i8
  ; [sparrow-valkey.adb:329:13]
  ; CALL Shut_Down
  ; apply Shut_Down (procedure)
  %t10 = getelementptr i8, ptr %this_s12532, i64 226  ; field
  %t13 = load i8, ptr %ignored_s12533
  store i8 %t13, ptr %t12  ; copy-in
  call void @sparrow__tls__shut_down_s2909406275(ptr %t10, ptr %t12)
  %t14 = load i8, ptr %t12  ; copy-out
  %t17 = sext i8 %t14 to i32
  %t18 = icmp sge i32 %t17, 0
  %t19 = icmp sle i32 %t17, 4
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L1956, label %L1955, !prof !1
L1955:
  br label %L1957
L1957:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L1956:
  store i8 %t14, ptr %ignored_s12533  ; OUT param copy-back
  ; [sparrow-valkey.adb:331:10]
  ; CALL Free
  ; apply Free (procedure)
  %t23 = getelementptr i8, ptr %this_s12532, i64 226  ; field
  call void @sparrow__tls__free_s2356184169(ptr %t23)
  br label %L1952
L1954:
  br label %L1952
  ; -- END IF
L1952:
  ; [sparrow-valkey.adb:333:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t25 = getelementptr i8, ptr %this_s12532, i64 13  ; field
  %t26 = call i8 @sparrow__tls__is_open_s3542379335(ptr %t25)
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L1959, label %L1960  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1959:
  ; [sparrow-valkey.adb:334:10]
  ; CALL Close
  ; apply Close (procedure)
  %t29 = getelementptr i8, ptr %this_s12532, i64 13  ; field
  call void @sparrow__tls__close_s4137191494(ptr %t29)
  br label %L1958
L1960:
  br label %L1958
  ; -- END IF
L1958:
  ; [sparrow-valkey.adb:336:7]
  ; IF statement
  ; -- evaluate condition
  %t31 = getelementptr i8, ptr %this_s12532, i64 4  ; field
  %t32 = load i64, ptr %t31  ; .Socket
  %t34 = icmp ne i64 %t32, -1
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L1962, label %L1963  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1962:
  ; [sparrow-valkey.adb:337:10]
  ; CALL Close
  ; apply Close (procedure)
  %t38 = getelementptr i8, ptr %this_s12532, i64 4  ; field
  %t39 = load i64, ptr %t38  ; .Socket
  call void @sparrow__io__close_s2769315645(i64 %t39)
  ; [sparrow-valkey.adb:338:10]
  ; ASSIGN .Socket :=
  %t41 = getelementptr i8, ptr %this_s12532, i64 4  ; field
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %t41  ; assignment
  br label %L1961
L1963:
  br label %L1961
  ; -- END IF
L1961:
  ; [sparrow-valkey.adb:340:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t44 = getelementptr i8, ptr %this_s12532, i64 462  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t44)
  ; [sparrow-valkey.adb:341:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t46 = getelementptr i8, ptr %this_s12532, i64 483  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t46)
  ; [sparrow-valkey.adb:342:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t48 = getelementptr i8, ptr %this_s12532, i64 513  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t48)
  ; [sparrow-valkey.adb:343:7]
  ; ASSIGN .Argument_Sum :=
  %t50 = getelementptr i8, ptr %this_s12532, i64 504  ; field
  %t51 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t51, ptr %t50  ; assignment
  ; [sparrow-valkey.adb:344:7]
  ; ASSIGN .Building :=
  %t53 = getelementptr i8, ptr %this_s12532, i64 508  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t53  ; assignment
  ; [sparrow-valkey.adb:345:7]
  ; ASSIGN .Sent :=
  %t56 = getelementptr i8, ptr %this_s12532, i64 509  ; field
  %t57 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t57, ptr %t56  ; assignment
  ; [sparrow-valkey.adb:346:7]
  ; ASSIGN .Taken :=
  %t59 = getelementptr i8, ptr %this_s12532, i64 534  ; field
  %t60 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t60, ptr %t59  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-valkey.adb:349:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__finalize_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1965, label %L1964, !prof !1  ; stack extent probe
L1964:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1965
L1965:
  %this_s12534 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:351:7]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__valkey__close_s3557550934(ptr %this_s12534)
  ; [sparrow-valkey.adb:352:7]
  ; CALL Free
  ; apply Free (procedure)
  %t7 = getelementptr i8, ptr %this_s12534, i64 462  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t7)
  ; [sparrow-valkey.adb:353:7]
  ; CALL Free
  ; apply Free (procedure)
  %t9 = getelementptr i8, ptr %this_s12534, i64 483  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t9)
  ; [sparrow-valkey.adb:354:7]
  ; CALL Free
  ; apply Free (procedure)
  %t11 = getelementptr i8, ptr %this_s12534, i64 513  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t11)
  ret void
}


; ============================================================
; PROCEDURE End_Command
  ; [sparrow-valkey.adb:361:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__end_command_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1967, label %L1966, !prof !1  ; stack extent probe
L1966:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1967
L1967:
  %this_s12536 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:363:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12536, i64 508  ; field
  %t9 = load i8, ptr %t8  ; .Building
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L1969, label %L1970  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1969:
  ; [sparrow-valkey.adb:364:10]
  ; CALL Append
  ; apply Append (procedure)
  %t12 = getelementptr i8, ptr %this_s12536, i64 462  ; field
  ; apply Header (function)
  %t14 = getelementptr i8, ptr %this_s12536, i64 504  ; field
  %t15 = load i32, ptr %t14  ; .Argument_Sum
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L1972, label %L1971, !prof !1
L1971:
  br label %L1973
L1973:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L1972:
  %t22 = call {ptr, ptr} @sparrow__valkey_protocol__header_s4000210170(i32 %t15)
  call void @sparrow__buffers__append_s3228682939(ptr %t12, {ptr, ptr} %t22)
  ; [sparrow-valkey.adb:365:10]
  ; CALL Append
  ; apply Append (procedure)
  %t24 = getelementptr i8, ptr %this_s12536, i64 462  ; field
  ; apply Content (function)
  %t26 = getelementptr i8, ptr %this_s12536, i64 483  ; field
  %t27 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t26)
  call void @sparrow__buffers__append_s3228682939(ptr %t24, {ptr, ptr} %t27)
  ; [sparrow-valkey.adb:366:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t29 = getelementptr i8, ptr %this_s12536, i64 483  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t29)
  ; [sparrow-valkey.adb:367:10]
  ; ASSIGN .Building :=
  %t31 = getelementptr i8, ptr %this_s12536, i64 508  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t31  ; assignment
  ; [sparrow-valkey.adb:368:10]
  ; ASSIGN .Argument_Sum :=
  %t34 = getelementptr i8, ptr %this_s12536, i64 504  ; field
  %t35 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t35, ptr %t34  ; assignment
  ; [sparrow-valkey.adb:369:10]
  ; ASSIGN .Sent :=
  %t37 = getelementptr i8, ptr %this_s12536, i64 509  ; field
  %t39 = getelementptr i8, ptr %this_s12536, i64 509  ; field
  %t40 = load i32, ptr %t39  ; .Sent
  %t41 = add i32 0, 1
  %t43 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t40, i32 %t41)
  %t44 = extractvalue {i32, i1} %t43, 0
  %t45 = extractvalue {i32, i1} %t43, 1
  br i1 %t45, label %L1974, label %L1975, !prof !0
L1974:
  br label %L1973  ; arithmetic overflow
L1975:
  %t48 = icmp sge i32 %t44, 0
  %t49 = icmp sle i32 %t44, 2147483647
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L1977, label %L1976, !prof !1
L1976:
  br label %L1973  ; bound check
L1977:
  store i32 %t44, ptr %t37  ; assignment
  br label %L1968
L1970:
  br label %L1968
  ; -- END IF
L1968:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Start
  ; [sparrow-valkey.adb:373:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__start_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12538 = alloca {ptr, ptr}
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
  %this_s12537 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12538
  ; [sparrow-valkey.adb:375:7]
  ; CALL End_Command
  ; apply End_Command (procedure)
  call void @sparrow__valkey__end_command_s3557550934(ptr %this_s12537)
  ; [sparrow-valkey.adb:376:7]
  ; ASSIGN .Building :=
  %t7 = getelementptr i8, ptr %this_s12537, i64 508  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t7  ; assignment
  ; [sparrow-valkey.adb:377:7]
  ; CALL Add
  ; apply Add (procedure)
  %t10 = load {ptr, ptr}, ptr %name_s12538
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12537, {ptr, ptr} %t10)
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-valkey.adb:380:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__add_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %argument_s12540 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1981, label %L1980, !prof !1  ; stack extent probe
L1980:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1981
L1981:
  %this_s12539 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %argument_s12540
  ; [sparrow-valkey.adb:382:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12539, i64 508  ; field
  %t7 = load i8, ptr %t6  ; .Building
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br i1 %t11, label %L1983, label %L1984  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1983:
  ; [sparrow-valkey.adb:383:10]
  ; RAISE program_error
  %t12 = getelementptr [17 x i8], ptr @.str43, i64 0, i64 0
  store ptr %t12, ptr @__pending_detail  ; the next raise's message
  %t13 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t13)  ; raise statement
  unreachable
L1984:
  br label %L1982
  ; -- END IF
L1982:
  ; [sparrow-valkey.adb:385:7]
  ; CALL Append_Argument
  ; apply Append_Argument (procedure)
  %t15 = getelementptr i8, ptr %this_s12539, i64 483  ; field
  %t16 = load {ptr, ptr}, ptr %argument_s12540
  call void @sparrow__valkey_protocol__append_argument_s3228682939(ptr %t15, {ptr, ptr} %t16)
  ; [sparrow-valkey.adb:386:7]
  ; ASSIGN .Argument_Sum :=
  %t18 = getelementptr i8, ptr %this_s12539, i64 504  ; field
  %t20 = getelementptr i8, ptr %this_s12539, i64 504  ; field
  %t21 = load i32, ptr %t20  ; .Argument_Sum
  %t22 = add i32 0, 1
  %t24 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t21, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L1985, label %L1986, !prof !0
L1985:
  br label %L1987
L1987:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; arithmetic overflow
  unreachable
L1986:
  %t30 = icmp sge i32 %t25, 0
  %t31 = icmp sle i32 %t25, 2147483647
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L1989, label %L1988, !prof !1
L1988:
  br label %L1987  ; bound check
L1989:
  store i32 %t25, ptr %t18  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-valkey.adb:389:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__add_s2330552799(ptr nonnull noalias dereferenceable(538) %p0, i64 %p1) {
entry:
  %argument_s12542 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1991, label %L1990, !prof !1  ; stack extent probe
L1990:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1991
L1991:
  %this_s12541 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %argument_s12542
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:391:7]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Decimal_Image (function)
  %t8 = load i64, ptr %argument_s12542
  %t9 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t8)
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12541, {ptr, ptr} %t9)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Flush
  ; [sparrow-valkey.adb:394:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__flush_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1993, label %L1992, !prof !1  ; stack extent probe
L1992:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1993
L1993:
  %this_s12543 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:396:7]
  ; CALL End_Command
  ; apply End_Command (procedure)
  call void @sparrow__valkey__end_command_s3557550934(ptr %this_s12543)
  ; [sparrow-valkey.adb:397:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = getelementptr i8, ptr %this_s12543, i64 462  ; field
  %t8 = getelementptr i8, ptr %t7, i64 20  ; field
  %t9 = load i8, ptr %t8  ; .Overflowed
  %t10 = icmp ne i8 %t9, 0
  br label %Lorelse_check1997
Lorelse_check1997:
  br i1 %t10, label %Lorelse_done1996, label %Lorelse_right1995
Lorelse_right1995:
  %t12 = getelementptr i8, ptr %this_s12543, i64 483  ; field
  %t13 = getelementptr i8, ptr %t12, i64 20  ; field
  %t14 = load i8, ptr %t13  ; .Overflowed
  %t15 = icmp ne i8 %t14, 0
  br label %Lorelse_merge1998
Lorelse_merge1998:
  br label %Lorelse_done1996
Lorelse_done1996:
  %t16 = phi i1 [ true, %Lorelse_check1997 ], [ %t15, %Lorelse_merge1998 ]
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L1999, label %L2000  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1999:
  ; [sparrow-valkey.adb:398:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t20 = getelementptr [26 x i8], ptr @.str44, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t20, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd36, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12543, {ptr, ptr} %fat)
  br label %L1994
L2000:
  br label %L1994
  ; -- END IF
L1994:
  ; [sparrow-valkey.adb:400:7]
  ; IF statement
  ; -- evaluate condition
  %t24 = getelementptr i8, ptr %this_s12543, i64 462  ; field
  %t25 = getelementptr i8, ptr %t24, i64 16  ; field
  %t26 = load i32, ptr %t25  ; .Length
  %t27 = add i32 0, 0
  %t28 = icmp sgt i32 %t26, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L2002, label %L2003  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2002:
  ; [sparrow-valkey.adb:401:10]
  ; CALL Send_Output
  ; apply Send_Output (procedure)
  call void @sparrow__valkey__send_output_s3557550934(ptr %this_s12543)
  br label %L2001
L2003:
  br label %L2001
  ; -- END IF
L2001:
  ret void
}


; ============================================================
; FUNCTION Reply_At
  ; [sparrow-valkey.adb:406:4]
; ============================================================
define linkonce_odr i176 @sparrow__valkey__reply_at_s2483593144(ptr nonnull readonly nocapture dereferenceable(538) %p0, i32 %p1) {
entry:
  %position_s12546 = alloca i32
  %item_s12547 = alloca [21 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t41 = alloca i168, align 8  ; the result came back as a value
  %t43 = alloca [22 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2005, label %L2004, !prof !1  ; stack extent probe
L2004:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2005
L2005:
  %this_s12545 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %position_s12546
  ; [sparrow-valkey.adb:407:7]
  ; CONST Item : ptr
  ; apply Element_At (function)
  %t7 = getelementptr i8, ptr %this_s12545, i64 513  ; field
  %t8 = getelementptr i8, ptr %t7, i64 0  ; field
  %t9 = load {ptr, ptr}, ptr %t8  ; .Data
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = icmp eq ptr %a.data, null
  br i1 %t16, label %L2006, label %L2007, !prof !0
L2006:
  br label %L2008
L2008:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; access check (null dereference)
  unreachable
L2007:
  %t18 = add i32 0, 1
  %t20 = getelementptr i8, ptr %this_s12545, i64 513  ; field
  %t21 = getelementptr i8, ptr %t20, i64 16  ; field
  %t22 = load i32, ptr %t21  ; .Length
  %t23 = icmp slt i32 %t18, %a1.first
  %t24 = icmp sgt i32 %t18, %a1.last
  %t25 = or i1 %t23, %t24
  %t26 = icmp slt i32 %t22, %a1.first
  %t27 = or i1 %t25, %t26
  %t28 = icmp sgt i32 %t22, %a1.last
  %t29 = or i1 %t27, %t28
  %t30 = icmp sle i32 %t18, %t22
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L2009, label %L2010, !prof !0
L2009:
  br label %L2008  ; slice bound outside array
L2010:
  %t32 = sub i32 %t18, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t32  ; &A (slice'FIRST)
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t18, ptr %a1.first.addr.35
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t22, ptr %a1.last.addr.36
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t39 = load i32, ptr %position_s12546, !range !7
  %t40 = call i168 @sparrow__valkey_protocol__element_at_s3526941882({ptr, ptr} %fat, i32 %t39)
  store i168 %t40, ptr %t41, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12547, ptr %t41, i64 21, i1 false)
  ; [sparrow-valkey.adb:410:7]
  ; RETURN from Reply_At
  %t44 = getelementptr i8, ptr %t43, i64 0  ; field
  ; [sparrow-valkey.adb:411:19]
  ; CASE expression
  ; -- evaluate selecting expression
  %t46 = getelementptr i8, ptr %item_s12547, i64 0  ; field
  %t47 = load i8, ptr %t46  ; .Kind
  ; -- dispatch 6 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %t47, label %L2017 [ i8 0, label %L2012 i8 1, label %L2013 i8 2, label %L2014 i8 3, label %L2015 i8 5, label %L2016 ]
  ; -- CASE expression alternatives
L2012:
  br label %L2018
L2018:
  br label %L2011
L2013:
  br label %L2019
L2019:
  br label %L2011
L2014:
  br label %L2020
L2020:
  br label %L2011
L2015:
  br label %L2021
L2021:
  br label %L2011
L2016:
  br label %L2022
L2022:
  br label %L2011
L2017:
  br label %L2023
L2023:
  br label %L2011
L2011:
  %t54 = phi i8 [ 0, %L2018 ], [ 1, %L2019 ], [ 2, %L2020 ], [ 3, %L2021 ], [ 5, %L2022 ], [ 4, %L2023 ]
  store i8 %t54, ptr %t44
  %t55 = getelementptr i8, ptr %t43, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t55, ptr %item_s12547, i64 21, i1 false)
  %t57 = load i176, ptr %t43, align 1  ; the result travels in registers
  ret i176 %t57
}


; ============================================================
; PROCEDURE Read_Reply
  ; [sparrow-valkey.adb:421:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__read_reply_s3166641221(ptr nonnull noalias dereferenceable(538) %p0, ptr nonnull noalias nocapture dereferenceable(22) %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.48 = alloca { ptr, i64, i64 }
  %ss.mark.50 = alloca { ptr, i64, i64 }
  %ss.mark.52 = alloca { ptr, i64, i64 }
  %found_s12550 = alloca [5 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t115 = alloca i176, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2025, label %L2024, !prof !1  ; stack extent probe
L2024:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2025
L2025:
  %this_s12548 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12549 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:423:7]
  ; CALL Flush
  ; apply Flush (procedure)
  call void @sparrow__valkey__flush_s3557550934(ptr %this_s12548)
  ; [sparrow-valkey.adb:425:7]
  ; IF statement
  ; -- evaluate condition
  %t9 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t10 = load i32, ptr %t9  ; .Taken
  %t12 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  %t13 = getelementptr i8, ptr %t12, i64 16  ; field
  %t14 = load i32, ptr %t13  ; .Length
  %t15 = icmp eq i32 %t10, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L2027, label %L2028  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2027:
  ; [sparrow-valkey.adb:426:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t19 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t19)
  ; [sparrow-valkey.adb:427:10]
  ; ASSIGN .Taken :=
  %t21 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t22 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t22, ptr %t21  ; assignment
  br label %L2026

  ; -- ELSIF #1
  ; [sparrow-valkey.adb:428:7]
L2028:
  %t24 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t25 = load i32, ptr %t24  ; .Taken
  %t26 = add i32 0, 65536
  %t27 = icmp sge i32 %t25, %t26
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L2029, label %L2030  ; ELSIF cond
L2029:
  ; [sparrow-valkey.adb:429:10]
  ; CALL Consume
  ; apply Consume (procedure)
  %t31 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  %t33 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t34 = load i32, ptr %t33  ; .Taken
  call void @sparrow__buffers__consume_s2906297748(ptr %t31, i32 %t34)
  ; [sparrow-valkey.adb:430:10]
  ; ASSIGN .Taken :=
  %t36 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t37, ptr %t36  ; assignment
  br label %L2026
L2030:
  br label %L2026
  ; -- END IF
L2026:
  ; [sparrow-valkey.adb:432:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t39 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  %t43 = icmp sge i32 16384, 0
  %t44 = icmp sle i32 16384, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L2032, label %L2031, !prof !1
L2031:
  br label %L2033
L2033:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t46)  ; bound check
  unreachable
L2032:
  call void @sparrow__buffers__reserve_s2906297748(ptr %t39, i32 16384)
  ; [sparrow-valkey.adb:433:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2034
  ; -- loop header (L2034)
L2034:
  %ss.mark.entry.49 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.49, ptr %ss.mark.48
  br label %L2035
  ; -- loop body (L2035)
L2035:
  %ss.mark.entry.51 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.51, ptr %ss.mark.50
  ; [sparrow-valkey.adb:434:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.53 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.53, ptr %ss.mark.52
  ; [sparrow-valkey.adb:435:13]
  ; CONST Found : ptr
  ; apply Scan (function)
  %t56 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  %t57 = getelementptr i8, ptr %t56, i64 0  ; field
  %t58 = load {ptr, ptr}, ptr %t57  ; .Data
  %a.data = extractvalue {ptr, ptr} %t58, 0
  %a.bounds = extractvalue {ptr, ptr} %t58, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t65 = icmp eq ptr %a.data, null
  br i1 %t65, label %L2037, label %L2038, !prof !0
L2037:
  br label %L2033  ; access check (null dereference)
L2038:
  %t67 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t68 = load i32, ptr %t67  ; .Taken
  %t69 = add i32 0, 1
  %t71 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t68, i32 %t69)
  %t72 = extractvalue {i32, i1} %t71, 0
  %t73 = extractvalue {i32, i1} %t71, 1
  br i1 %t73, label %L2039, label %L2040, !prof !0
L2039:
  br label %L2033  ; arithmetic overflow
L2040:
  %t75 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  %t76 = getelementptr i8, ptr %t75, i64 16  ; field
  %t77 = load i32, ptr %t76  ; .Length
  %t78 = icmp slt i32 %t72, %a1.first
  %t79 = icmp sgt i32 %t72, %a1.last
  %t80 = or i1 %t78, %t79
  %t81 = icmp slt i32 %t77, %a1.first
  %t82 = or i1 %t80, %t81
  %t83 = icmp sgt i32 %t77, %a1.last
  %t84 = or i1 %t82, %t83
  %t85 = icmp sle i32 %t72, %t77
  %t86 = and i1 %t84, %t85
  br i1 %t86, label %L2041, label %L2042, !prof !0
L2041:
  br label %L2033  ; slice bound outside array
L2042:
  %t87 = sub i32 %t72, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t87  ; &A (slice'FIRST)
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t72, ptr %a1.first.addr.90
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t77, ptr %a1.last.addr.91
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t94 = call ptr @sparrow__valkey_protocol__scan_s3792768632({ptr, ptr} %fat)
  call void @llvm.memmove.p0.p0.i64(ptr %found_s12550, ptr %t94, i64 5, i1 false)
  ; [sparrow-valkey.adb:438:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t97 = getelementptr i8, ptr %found_s12550, i64 0  ; field
  %t98 = load i8, ptr %t97  ; .Outcome
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t98, label %L2043 [ i8 0, label %L2044 i8 2, label %L2045 i8 1, label %L2046 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L2044)
L2044:
  ; [sparrow-valkey.adb:440:19]
  ; ASSIGN Answer :=
  ; apply Reply_At (function)
  %t102 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t103 = load i32, ptr %t102  ; .Taken
  %t104 = add i32 0, 1
  %t106 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t103, i32 %t104)
  %t107 = extractvalue {i32, i1} %t106, 0
  %t108 = extractvalue {i32, i1} %t106, 1
  br i1 %t108, label %L2047, label %L2048, !prof !0
L2047:
  br label %L2033  ; arithmetic overflow
L2048:
  %t111 = icmp sge i32 %t107, 1
  %t112 = icmp sle i32 %t107, 2147483647
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L2050, label %L2049, !prof !1
L2049:
  br label %L2033  ; bound check
L2050:
  %t114 = call i176 @sparrow__valkey__reply_at_s2483593144(ptr %this_s12548, i32 %t107)
  store i176 %t114, ptr %t115, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %answer_s12549, ptr %t115, i64 22, i1 false)
  ; [sparrow-valkey.adb:441:19]
  ; ASSIGN .Taken :=
  %t118 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t120 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t121 = load i32, ptr %t120  ; .Taken
  %t123 = getelementptr i8, ptr %found_s12550, i64 0  ; field
  %t124 = load i8, ptr %t123  ; .Outcome
  %t126 = icmp eq i8 %t124, 0
  br i1 %t126, label %L2052, label %L2051, !prof !1
L2051:
  br label %L2033  ; discriminant check failed
L2052:
  %t127 = getelementptr i8, ptr %found_s12550, i64 1  ; field
  %t128 = load i32, ptr %t127  ; .Length
  %t130 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t121, i32 %t128)
  %t131 = extractvalue {i32, i1} %t130, 0
  %t132 = extractvalue {i32, i1} %t130, 1
  br i1 %t132, label %L2053, label %L2054, !prof !0
L2053:
  br label %L2033  ; arithmetic overflow
L2054:
  %t135 = icmp sge i32 %t131, 0
  %t136 = icmp sle i32 %t131, 2147483647
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L2056, label %L2055, !prof !1
L2055:
  br label %L2033  ; bound check
L2056:
  store i32 %t131, ptr %t118  ; assignment
  ; [sparrow-valkey.adb:442:19]
  ; ASSIGN .Sent :=
  %t139 = getelementptr i8, ptr %this_s12548, i64 509  ; field
  %t141 = getelementptr i8, ptr %this_s12548, i64 509  ; field
  %t142 = load i32, ptr %t141  ; .Sent
  %t143 = add i32 0, 1
  %t145 = sub nsw i32 %t142, %t143  ; wrapping here is erroneous or impossible
  %t148 = icmp sge i32 %t145, 0
  %t149 = icmp sle i32 %t145, 2147483647
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L2058, label %L2057, !prof !1
L2057:
  br label %L2033  ; bound check
L2058:
  store i32 %t145, ptr %t139  ; assignment
  ; [sparrow-valkey.adb:443:19]
  ; RETURN from Read_Reply
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
  ; -- alternative #2 body (L2045)
L2045:
  ; [sparrow-valkey.adb:445:19]
  ; CALL Fail
  ; apply Fail (procedure)
  %t153 = getelementptr [17 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.154 = insertvalue {ptr, ptr} undef, ptr %t153, 0
  %fat.155 = insertvalue {ptr, ptr} %fat.data.154, ptr @.bnd37, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12548, {ptr, ptr} %fat.155)
  br label %L2043
  ; -- alternative #3 body (L2046)
L2046:
  ; [sparrow-valkey.adb:447:19]
  ; CALL Receive_More
  ; apply Receive_More (procedure)
  call void @sparrow__valkey__receive_more_s3557550934(ptr %this_s12548)
  br label %L2043
  ; -- END CASE (L2043)
L2043:
  %ss.mark.held.157 = load { ptr, i64, i64 }, ptr %ss.mark.52
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.157)  ; secondary stack master left
  %ss.mark.held.158 = load { ptr, i64, i64 }, ptr %ss.mark.50
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.158)  ; secondary stack master left
  %ss.mark.held.159 = load { ptr, i64, i64 }, ptr %ss.mark.48
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.159)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L2034
  ; -- END LOOP (L2036)
L2036:
  %ss.mark.held.160 = load { ptr, i64, i64 }, ptr %ss.mark.48
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.160)  ; secondary stack master left
  %ss.mark.held.161 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.161)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Text
  ; [sparrow-valkey.adb:453:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr nonnull readonly nocapture dereferenceable(538) %p0, ptr nonnull readonly dereferenceable(22) %p1) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2060, label %L2059, !prof !1  ; stack extent probe
L2059:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2060
L2060:
  %this_s12551 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12552 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:454:22]
  ; RETURN from Text
  ; apply Slice (function)
  %t6 = getelementptr i8, ptr %this_s12551, i64 513  ; field
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %t7  ; .Data
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = icmp eq ptr %a.data, null
  br i1 %t15, label %L2061, label %L2062, !prof !0
L2061:
  br label %L2063
L2063:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; access check (null dereference)
  unreachable
L2062:
  %t17 = add i32 0, 1
  %t19 = getelementptr i8, ptr %this_s12551, i64 513  ; field
  %t20 = getelementptr i8, ptr %t19, i64 16  ; field
  %t21 = load i32, ptr %t20  ; .Length
  %t22 = icmp slt i32 %t17, %a1.first
  %t23 = icmp sgt i32 %t17, %a1.last
  %t24 = or i1 %t22, %t23
  %t25 = icmp slt i32 %t21, %a1.first
  %t26 = or i1 %t24, %t25
  %t27 = icmp sgt i32 %t21, %a1.last
  %t28 = or i1 %t26, %t27
  %t29 = icmp sle i32 %t17, %t21
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L2064, label %L2065, !prof !0
L2064:
  br label %L2063  ; slice bound outside array
L2065:
  %t31 = sub i32 %t17, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t31  ; &A (slice'FIRST)
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t17, ptr %a1.first.addr.34
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t21, ptr %a1.last.addr.35
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t39 = getelementptr i8, ptr %answer_s12552, i64 1  ; field
  %t40 = getelementptr i8, ptr %t39, i64 1  ; field
  %t41 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %fat, ptr %t40)
  %a.data.42 = extractvalue {ptr, ptr} %t41, 0
  %a.bounds.43 = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.47 = load i32, ptr %a1.last.addr.46
  %t48 = sext i32 %a1.first.45 to i64
  %t49 = sext i32 %a1.last.47 to i64
  %t50 = sub i64 %t49, %t48
  %t51 = add i64 %t50, 1
  %t52 = icmp sgt i64 %t48, %t49
  %t53 = select i1 %t52, i64 0, i64 %t51
  %t54 = mul i64 %t53, 1
  %a.block.bytes = add i64 %t54, 8  ; bounds and elements together
  %a.bounds.56 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.57 = getelementptr i8, ptr %a.bounds.56, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.56, ptr %a.bounds.43, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.57, ptr %a.data.42, i64 %t54, i1 false)
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.57, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %a.bounds.56, 1
  ret {ptr, ptr} %fat.59
}


; ============================================================
; FUNCTION Item
  ; [sparrow-valkey.adb:456:4]
; ============================================================
; PROCEDURE Run
  ; [sparrow-valkey.adb:474:4]
; ============================================================
; FUNCTION Unexpected
  ; [sparrow-valkey.adb:482:4]
; ============================================================
; FUNCTION Get
  ; [sparrow-valkey.adb:485:4]
; ============================================================
; PROCEDURE Set
  ; [sparrow-valkey.adb:498:4]
; ============================================================
; PROCEDURE Delete
  ; [sparrow-valkey.adb:511:4]
; ============================================================
; FUNCTION Number_Of
  ; [sparrow-valkey.adb:520:4]
; ============================================================
; FUNCTION Exists
  ; [sparrow-valkey.adb:530:4]
; ============================================================
; FUNCTION Increment
  ; [sparrow-valkey.adb:537:4]
; ============================================================
; FUNCTION Increment
  ; [sparrow-valkey.adb:545:4]
; ============================================================
; FUNCTION Set_If_Absent
  ; [sparrow-valkey.adb:573:4]
; ============================================================
; FUNCTION Expire
  ; [sparrow-valkey.adb:587:4]
; Package body elaboration
define linkonce_odr void @sparrow__valkey___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__valkey__is_connected_s3243197883.elab  ; Is_Connected body elaborated
  store i1 true, ptr @sparrow__valkey__replies_due_s4181397617.elab  ; Replies_Due body elaborated
  store i1 true, ptr @sparrow__valkey__kind_s3476721760.elab  ; Kind body elaborated
  store i1 true, ptr @sparrow__valkey__number_s3390785695.elab  ; Number body elaborated
  store i1 true, ptr @sparrow__valkey__count_s2509566663.elab  ; Count body elaborated
  store i1 true, ptr @sparrow__valkey__server_at_s2588335536.elab  ; Server_At body elaborated
  store i1 true, ptr @sparrow__valkey__connect_s2833065568.elab  ; Connect body elaborated
  store i1 true, ptr @sparrow__valkey__close_s3557550934.elab  ; Close body elaborated
  store i1 true, ptr @sparrow__valkey__finalize_s3557550934.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__valkey__start_s3122384204.elab  ; Start body elaborated
  store i1 true, ptr @sparrow__valkey__add_s3122384204.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__valkey__add_s2330552799.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__valkey__flush_s3557550934.elab  ; Flush body elaborated
  store i1 true, ptr @sparrow__valkey__read_reply_s3166641221.elab  ; Read_Reply body elaborated
  store i1 true, ptr @sparrow__valkey__text_s2337787183.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__valkey__item_s4082070171.elab  ; Item body elaborated
  store i1 true, ptr @sparrow__valkey__get_s3724478544.elab  ; Get body elaborated
  store i1 true, ptr @sparrow__valkey__set_s2930800625.elab  ; Set body elaborated
  store i1 true, ptr @sparrow__valkey__delete_s3122384204.elab  ; Delete body elaborated
  store i1 true, ptr @sparrow__valkey__exists_s2865519297.elab  ; Exists body elaborated
  store i1 true, ptr @sparrow__valkey__increment_s4088431460.elab  ; Increment body elaborated
  store i1 true, ptr @sparrow__valkey__increment_s3767309237.elab  ; Increment body elaborated
  store i1 true, ptr @sparrow__valkey__set_if_absent_s3835330728.elab  ; Set_If_Absent body elaborated
  store i1 true, ptr @sparrow__valkey__expire_s3825336290.elab  ; Expire body elaborated
  store i1 true, ptr @sparrow__valkey.elab  ; Valkey body elaborated
  ret void
}


; String constants
@sparrow__valkey.elab = linkonce_odr global i1 false
@sparrow__valkey__server_at_s2588335536.elab = linkonce_odr global i1 false
@sparrow__valkey__is_connected_s3243197883.elab = linkonce_odr global i1 false
@sparrow__valkey__connect_s2833065568.elab = linkonce_odr global i1 false
@sparrow__valkey__close_s3557550934.elab = linkonce_odr global i1 false
@sparrow__valkey__replies_due_s4181397617.elab = linkonce_odr global i1 false
@sparrow__valkey__get_s3724478544.elab = linkonce_odr global i1 false
@sparrow__valkey__set_s2930800625.elab = linkonce_odr global i1 false
@sparrow__valkey__delete_s3122384204.elab = linkonce_odr global i1 false
@sparrow__valkey__exists_s2865519297.elab = linkonce_odr global i1 false
@sparrow__valkey__increment_s4088431460.elab = linkonce_odr global i1 false
@sparrow__valkey__increment_s3767309237.elab = linkonce_odr global i1 false
@sparrow__valkey__set_if_absent_s3835330728.elab = linkonce_odr global i1 false
@sparrow__valkey__expire_s3825336290.elab = linkonce_odr global i1 false
@sparrow__valkey__start_s3122384204.elab = linkonce_odr global i1 false
@sparrow__valkey__add_s3122384204.elab = linkonce_odr global i1 false
@sparrow__valkey__add_s2330552799.elab = linkonce_odr global i1 false
@sparrow__valkey__flush_s3557550934.elab = linkonce_odr global i1 false
@sparrow__valkey__read_reply_s3166641221.elab = linkonce_odr global i1 false
@sparrow__valkey__kind_s3476721760.elab = linkonce_odr global i1 false
@sparrow__valkey__text_s2337787183.elab = linkonce_odr global i1 false
@sparrow__valkey__number_s3390785695.elab = linkonce_odr global i1 false
@sparrow__valkey__count_s2509566663.elab = linkonce_odr global i1 false
@sparrow__valkey__item_s4082070171.elab = linkonce_odr global i1 false
@sparrow__valkey__finalize_s3557550934.elab = linkonce_odr global i1 false
@.str17 = private unnamed_addr constant [7 x i8] c"valkey ", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [17 x i8] c"timed out sending", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [16 x i8] c"sending failed: ", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [17 x i8] c"timed out sending", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [16 x i8] c"sending failed: ", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [25 x i8] c"a reply too large to hold", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [29 x i8] c"timed out waiting for a reply", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [32 x i8] c"the server closed the connection", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [18 x i8] c"receiving failed: ", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [32 x i8] c"the server closed the connection", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [29 x i8] c"timed out waiting for a reply", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [18 x i8] c"receiving failed: ", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [1 x i8] c"[", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [1 x i8] c"]", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [7 x i8] c"valkey ", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [32 x i8] c": the host name does not resolve", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [7 x i8] c"valkey ", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [5 x i8] c"TLS: ", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [30 x i8] c"timed out in the TLS handshake", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [5 x i8] c"TLS: ", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [4 x i8] c"AUTH", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [6 x i8] c"SELECT", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [4 x i8] c"PING", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [17 x i8] c"Add before Start\00", align 2
@.str44 = private unnamed_addr constant [26 x i8] c"commands too large to send", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 26]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [17 x i8] c"a malformed reply", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
define linkonce_odr void @sparrow__valkey__pools__pool.initialize(ptr %0) personality ptr @__ada_personality {
entry:
  %t2 = alloca i32  ; finalization cursor
  %t4 = alloca ptr
  %t7 = alloca ptr  ; anonymous object
  store ptr null, ptr %t7
  %t45 = alloca i64  ; elements this build has already initialized
  %t46 = alloca i32  ; finalization cursor
  %t47 = alloca ptr  ; elements this build has already initialized
  store ptr null, ptr %t47
  %t49 = alloca ptr
  %t53 = alloca i64  ; element index
  %t66 = alloca ptr
  %t74 = alloca i64  ; element index
  %t91 = alloca ptr  ; anonymous object
  store ptr null, ptr %t91
  %t92 = alloca i64  ; anonymous element count
  %t97 = alloca ptr
  %t105 = alloca i64  ; element index
  %t1 = getelementptr i8, ptr %0, i64 0
  store i32 0, ptr %t2
  %t3 = call ptr @__ada_master_current()
  store ptr %t3, ptr %t4
  br label %L2233
L2235:
  %t5 = load ptr, ptr %t4
  call void @__ada_master_unwind(ptr %t5)
  br label %L2234
L2233:
  %t6 = getelementptr i8, ptr %t1, i64 8  ; Where
  invoke void @sparrow__valkey__server.initialize(ptr %t6)
          to label %L2237 unwind label %L2236
L2237:
  store ptr %t6, ptr %t7
  store i32 1, ptr %t2
  %t8 = getelementptr i8, ptr %t1, i64 0
  %t9 = load i32, ptr %t8  ; instance discriminant
  %t10 = sext i32 %t9 to i64
  %t13 = add i64 0, 4
  %t15 = add i64 %t13, 109
  %t18 = add i64 48, 4
  %t21 = sext i64 1 to i128
  %t22 = sext i64 %t10 to i128
  %t23 = sub i128 %t22, %t21
  %t24 = add i128 %t23, 1
  %t25 = icmp sgt i128 %t21, %t22
  %t26 = select i1 %t25, i128 0, i128 %t24
  %t27 = trunc i128 %t26 to i64
  %t28 = mul i64 1, %t27
  %t29 = add i64 %t18, %t28
  %t31 = add i64 %t29, 4
  %t32 = add i64 %t15, %t31
  %t33 = getelementptr i8, ptr %t1, i64 %t32  ; Links
  %t35 = getelementptr i8, ptr %t1, i64 0  ; field
  %t36 = load i32, ptr %t35  ; .Size
  %t37 = sext i32 %t36 to i64
  %t38 = sext i64 1 to i128
  %t39 = sext i64 %t37 to i128
  %t40 = sub i128 %t39, %t38
  %t41 = add i128 %t40, 1
  %t42 = icmp sgt i128 %t38, %t39
  %t43 = select i1 %t42, i128 0, i128 %t41
  %t44 = trunc i128 %t43 to i64
  store i64 0, ptr %t45
  store i32 1, ptr %t46
  store ptr %t33, ptr %t47
  %t48 = call ptr @__ada_master_current()
  store ptr %t48, ptr %t49
  br label %L2238
L2240:
  %t50 = load ptr, ptr %t49
  call void @__ada_master_unwind(ptr %t50)
  br label %L2239
L2238:
  %t54 = icmp uge i64 0, %t44
  br i1 %t54, label %L2245, label %L2242, !prof !5  ; -> loop.exit / loop.init
L2242:
  store i64 0, ptr %t53
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2243
L2243:
  %t56 = load i64, ptr %t53
  %t57 = mul i64 %t56, 538
  %t58 = getelementptr i8, ptr %t33, i64 %t57
  invoke void @sparrow__valkey__connection.initialize(ptr %t58)
          to label %L2246 unwind label %L2241
L2246:
  %t59 = add i64 %t56, 1
  store i64 %t59, ptr %t45
  br label %L2244
L2244:
  %t60 = add nuw i64 %t56, 1
  store i64 %t60, ptr %t53
  %t61 = icmp ult i64 %t60, %t44
  br i1 %t61, label %L2243, label %L2245
L2245:
  br label %L2247
L2241:
  %t62 = landingpad { ptr, i32 }
          cleanup
  br label %L2240
L2239:
  %t63 = call i64 @__ada_current_exception()
  %t64 = load ptr, ptr @__reported_detail
  %t65 = call ptr @__ada_master_current()
  store ptr %t65, ptr %t66
  br label %L2248
L2250:
  %t67 = load ptr, ptr %t66
  call void @__ada_master_unwind(ptr %t67)
  br label %L2249
L2248:
  br label %L2252
L2252:
  %t68 = load i32, ptr %t46
  switch i32 %t68, label %L2253 [ i32 1, label %L2254 ]
L2254:
  store i32 0, ptr %t46
  %t69 = load ptr, ptr %t47
  %t70 = icmp ne ptr %t69, null
  br i1 %t70, label %L2255, label %L2252
L2255:
  store ptr null, ptr %t47
  %t71 = load i64, ptr %t45
  %t75 = sub i64 %t71, 1
  %t76 = icmp eq i64 %t71, 0
  br i1 %t76, label %L2259, label %L2256, !prof !5  ; -> loop.exit / loop.init
L2256:
  store i64 %t75, ptr %t74
  %iteration.mark.77 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2257
L2257:
  %t78 = load i64, ptr %t74
  %t79 = mul i64 %t78, 538
  %t80 = getelementptr i8, ptr %t69, i64 %t79
  invoke void @sparrow__valkey__connection.finalize(ptr %t80)
          to label %L2260 unwind label %L2251
L2260:
  br label %L2258
L2258:
  %t81 = icmp eq i64 %t78, 0
  br i1 %t81, label %L2259, label %L2261  ; -> loop.exit / loop.inc
L2261:
  %t82 = sub nuw i64 %t78, 1
  store i64 %t82, ptr %t74
  br label %L2257
L2259:
  br label %L2252
L2251:
  %t83 = landingpad { ptr, i32 }
          cleanup
  br label %L2250
L2249:
  store i8 1, ptr @__finalize_failed
  br label %L2252
L2253:
  %t84 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t85 = icmp ne i8 %t84, 0
  br i1 %t85, label %L2262, label %L2263, !prof !0
L2262:
  %t86 = ptrtoint ptr @__exc.program_error to i64
  %t87 = inttoptr i64 %t86 to ptr
  store ptr %t87, ptr @__current_exception  ; a Finalize propagated an exception
  %t88 = load ptr, ptr @__pending_detail
  store ptr %t88, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2235
L2263:
  store ptr %t64, ptr @__pending_detail  ; its message goes on too
  %t89 = inttoptr i64 %t63 to ptr
  store ptr %t89, ptr @__current_exception  ; propagates after finalization
  %t90 = load ptr, ptr @__pending_detail
  store ptr %t90, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L2235
L2247:
  store ptr %t33, ptr %t91
  store i64 %t44, ptr %t92
  store i32 2, ptr %t2
  br label %L2264
L2236:
  %t93 = landingpad { ptr, i32 }
          cleanup
  br label %L2235
L2234:
  %t94 = call i64 @__ada_current_exception()
  %t95 = load ptr, ptr @__reported_detail
  %t96 = call ptr @__ada_master_current()
  store ptr %t96, ptr %t97
  br label %L2265
L2267:
  %t98 = load ptr, ptr %t97
  call void @__ada_master_unwind(ptr %t98)
  br label %L2266
L2265:
  br label %L2269
L2269:
  %t99 = load i32, ptr %t2
  switch i32 %t99, label %L2270 [ i32 1, label %L2271 i32 2, label %L2272 ]
L2272:
  store i32 1, ptr %t2
  %t100 = load ptr, ptr %t91
  %t101 = icmp ne ptr %t100, null
  br i1 %t101, label %L2273, label %L2269
L2273:
  store ptr null, ptr %t91
  %t102 = load i64, ptr %t92
  %t106 = sub i64 %t102, 1
  %t107 = icmp eq i64 %t102, 0
  br i1 %t107, label %L2277, label %L2274, !prof !5  ; -> loop.exit / loop.init
L2274:
  store i64 %t106, ptr %t105
  %iteration.mark.108 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2275
L2275:
  %t109 = load i64, ptr %t105
  %t110 = mul i64 %t109, 538
  %t111 = getelementptr i8, ptr %t100, i64 %t110
  invoke void @sparrow__valkey__connection.finalize(ptr %t111)
          to label %L2278 unwind label %L2268
L2278:
  br label %L2276
L2276:
  %t112 = icmp eq i64 %t109, 0
  br i1 %t112, label %L2277, label %L2279  ; -> loop.exit / loop.inc
L2279:
  %t113 = sub nuw i64 %t109, 1
  store i64 %t113, ptr %t105
  br label %L2275
L2277:
  br label %L2269
L2271:
  store i32 0, ptr %t2
  %t114 = load ptr, ptr %t7
  %t115 = icmp ne ptr %t114, null
  br i1 %t115, label %L2280, label %L2269
L2280:
  store ptr null, ptr %t7
  invoke void @sparrow__valkey__server.finalize(ptr %t114)
          to label %L2281 unwind label %L2268
L2281:
  br label %L2269
L2268:
  %t116 = landingpad { ptr, i32 }
          cleanup
  br label %L2267
L2266:
  store i8 1, ptr @__finalize_failed
  br label %L2269
L2270:
  %t117 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t118 = icmp ne i8 %t117, 0
  br i1 %t118, label %L2282, label %L2283, !prof !0
L2282:
  br label %L2284
L2284:
  %t119 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t119)  ; a Finalize propagated an exception
  unreachable
L2283:
  store ptr %t95, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t94)  ; propagates after finalization
  unreachable
L2264:
  ret void
}

define linkonce_odr void @sparrow__valkey__server.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 0  ; Host
  call void @sparrow__strings__str_unbound.adjust(ptr %t2)
  %t3 = getelementptr i8, ptr %t1, i64 28  ; User
  call void @sparrow__strings__str_unbound.adjust(ptr %t3)
  %t4 = getelementptr i8, ptr %t1, i64 52  ; Password
  call void @sparrow__strings__str_unbound.adjust(ptr %t4)
  %t5 = getelementptr i8, ptr %t1, i64 81  ; Trust_File
  call void @sparrow__strings__str_unbound.adjust(ptr %t5)
  ret void
}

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

define linkonce_odr void @sparrow__strings__str_unbound.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L2285
L2287:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L2286
L2285:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L2289 unwind label %L2288
L2289:
  br label %L2290
L2288:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L2287
L2286:
  store i8 1, ptr @__finalize_failed
  br label %L2290
L2290:
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__strings__adjust_s3860621379(ptr %t1)
  ret void
}

define linkonce_odr void @sparrow__valkey__server.initialize(ptr %0) personality ptr @__ada_personality {
entry:
  %t2 = alloca i32  ; finalization cursor
  %t4 = alloca ptr
  %t7 = alloca ptr  ; anonymous object
  store ptr null, ptr %t7
  %t9 = alloca ptr  ; anonymous object
  store ptr null, ptr %t9
  %t11 = alloca ptr  ; anonymous object
  store ptr null, ptr %t11
  %t13 = alloca ptr  ; anonymous object
  store ptr null, ptr %t13
  %t18 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  store i32 0, ptr %t2
  %t3 = call ptr @__ada_master_current()
  store ptr %t3, ptr %t4
  br label %L2314
L2316:
  %t5 = load ptr, ptr %t4
  call void @__ada_master_unwind(ptr %t5)
  br label %L2315
L2314:
  %t6 = getelementptr i8, ptr %t1, i64 0  ; Host
  invoke void @sparrow__strings__str_unbound.initialize(ptr %t6)
          to label %L2318 unwind label %L2317
L2318:
  store ptr %t6, ptr %t7
  store i32 1, ptr %t2
  %t8 = getelementptr i8, ptr %t1, i64 28  ; User
  invoke void @sparrow__strings__str_unbound.initialize(ptr %t8)
          to label %L2319 unwind label %L2317
L2319:
  store ptr %t8, ptr %t9
  store i32 2, ptr %t2
  %t10 = getelementptr i8, ptr %t1, i64 52  ; Password
  invoke void @sparrow__strings__str_unbound.initialize(ptr %t10)
          to label %L2320 unwind label %L2317
L2320:
  store ptr %t10, ptr %t11
  store i32 3, ptr %t2
  %t12 = getelementptr i8, ptr %t1, i64 81  ; Trust_File
  invoke void @sparrow__strings__str_unbound.initialize(ptr %t12)
          to label %L2321 unwind label %L2317
L2321:
  store ptr %t12, ptr %t13
  store i32 4, ptr %t2
  br label %L2322
L2317:
  %t14 = landingpad { ptr, i32 }
          cleanup
  br label %L2316
L2315:
  %t15 = call i64 @__ada_current_exception()
  %t16 = load ptr, ptr @__reported_detail
  %t17 = call ptr @__ada_master_current()
  store ptr %t17, ptr %t18
  br label %L2323
L2325:
  %t19 = load ptr, ptr %t18
  call void @__ada_master_unwind(ptr %t19)
  br label %L2324
L2323:
  br label %L2327
L2327:
  %t20 = load i32, ptr %t2
  switch i32 %t20, label %L2328 [ i32 1, label %L2329 i32 2, label %L2330 i32 3, label %L2331 i32 4, label %L2332 ]
L2332:
  store i32 3, ptr %t2
  %t21 = load ptr, ptr %t13
  %t22 = icmp ne ptr %t21, null
  br i1 %t22, label %L2333, label %L2327
L2333:
  store ptr null, ptr %t13
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t21)
          to label %L2334 unwind label %L2326
L2334:
  br label %L2327
L2331:
  store i32 2, ptr %t2
  %t23 = load ptr, ptr %t11
  %t24 = icmp ne ptr %t23, null
  br i1 %t24, label %L2335, label %L2327
L2335:
  store ptr null, ptr %t11
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t23)
          to label %L2336 unwind label %L2326
L2336:
  br label %L2327
L2330:
  store i32 1, ptr %t2
  %t25 = load ptr, ptr %t9
  %t26 = icmp ne ptr %t25, null
  br i1 %t26, label %L2337, label %L2327
L2337:
  store ptr null, ptr %t9
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t25)
          to label %L2338 unwind label %L2326
L2338:
  br label %L2327
L2329:
  store i32 0, ptr %t2
  %t27 = load ptr, ptr %t7
  %t28 = icmp ne ptr %t27, null
  br i1 %t28, label %L2339, label %L2327
L2339:
  store ptr null, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t27)
          to label %L2340 unwind label %L2326
L2340:
  br label %L2327
L2326:
  %t29 = landingpad { ptr, i32 }
          cleanup
  br label %L2325
L2324:
  store i8 1, ptr @__finalize_failed
  br label %L2327
L2328:
  %t30 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L2341, label %L2342, !prof !0
L2341:
  br label %L2343
L2343:
  %t32 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t32)  ; a Finalize propagated an exception
  unreachable
L2342:
  store ptr %t16, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t15)  ; propagates after finalization
  unreachable
L2322:
  ret void
}

define linkonce_odr void @sparrow__valkey__connection.initialize(ptr %0) personality ptr @__ada_personality {
entry:
  %t2 = alloca i32  ; finalization cursor
  %t4 = alloca ptr
  %t6 = alloca ptr  ; anonymous object
  store ptr null, ptr %t6
  %t8 = alloca ptr  ; anonymous object
  store ptr null, ptr %t8
  %t13 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  store i32 0, ptr %t2
  %t3 = call ptr @__ada_master_current()
  store ptr %t3, ptr %t4
  br label %L2344
L2346:
  %t5 = load ptr, ptr %t4
  call void @__ada_master_unwind(ptr %t5)
  br label %L2345
L2344:
  store ptr %t1, ptr %t6
  store i32 1, ptr %t2
  %t7 = getelementptr i8, ptr %t1, i64 438  ; Name
  invoke void @sparrow__strings__str_unbound.initialize(ptr %t7)
          to label %L2348 unwind label %L2347
L2348:
  store ptr %t7, ptr %t8
  store i32 2, ptr %t2
  br label %L2349
L2347:
  %t9 = landingpad { ptr, i32 }
          cleanup
  br label %L2346
L2345:
  %t10 = call i64 @__ada_current_exception()
  %t11 = load ptr, ptr @__reported_detail
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L2350
L2352:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L2351
L2350:
  br label %L2354
L2354:
  %t15 = load i32, ptr %t2
  switch i32 %t15, label %L2355 [ i32 1, label %L2356 i32 2, label %L2357 ]
L2357:
  store i32 1, ptr %t2
  %t16 = load ptr, ptr %t8
  %t17 = icmp ne ptr %t16, null
  br i1 %t17, label %L2358, label %L2354
L2358:
  store ptr null, ptr %t8
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t16)
          to label %L2359 unwind label %L2353
L2359:
  br label %L2354
L2356:
  store i32 0, ptr %t2
  %t18 = load ptr, ptr %t6
  %t19 = icmp ne ptr %t18, null
  br i1 %t19, label %L2360, label %L2354
L2360:
  store ptr null, ptr %t6
  br label %L2354
L2353:
  %t20 = landingpad { ptr, i32 }
          cleanup
  br label %L2352
L2351:
  store i8 1, ptr @__finalize_failed
  br label %L2354
L2355:
  %t21 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L2361, label %L2362, !prof !0
L2361:
  br label %L2363
L2363:
  %t23 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t23)  ; a Finalize propagated an exception
  unreachable
L2362:
  store ptr %t11, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t10)  ; propagates after finalization
  unreachable
L2349:
  ret void
}

define linkonce_odr void @sparrow__valkey__connection.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L2364
L2366:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L2365
L2364:
  invoke void @sparrow__valkey__finalize_s3557550934(ptr %t1)
          to label %L2368 unwind label %L2367
L2368:
  br label %L2369
L2367:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L2366
L2365:
  store i8 1, ptr @__finalize_failed
  br label %L2369
L2369:
  %t6 = getelementptr i8, ptr %t1, i64 438  ; Name
  call void @sparrow__strings__str_unbound.finalize(ptr %t6)
  ret void
}
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__tls__send_s4091191834(ptr nonnull dereferenceable(212), {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr nonnull readonly dereferenceable(212))  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__send_s3252951851(i64, {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(5))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__io__message_s3648455260(ptr nonnull readonly dereferenceable(5))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare i32 @sparrow__buffers__capacity_s2381659130(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__tls__receive_s4091191834(ptr nonnull dereferenceable(212), ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__extend_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__receive_s3252951851(i64, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(5))  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__resolve_all_s2173208088({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4))  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__connect_s2480532474(ptr nonnull readonly dereferenceable(17), i32, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(5), i64)  ; SEPARATE-boundary callee
declare void @sparrow__tls__open_client_s2706797692(ptr nonnull dereferenceable(213), i8, {ptr, ptr}, i8)  ; SEPARATE-boundary callee
declare i8 @sparrow__tls__is_open_s3542379335(ptr nonnull readonly dereferenceable(213))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__tls__last_failure_s3926599230(ptr nonnull readonly dereferenceable(213))  ; SEPARATE-boundary callee
declare void @sparrow__tls__start_client_s3993820098(ptr nonnull dereferenceable(212), ptr nonnull readonly dereferenceable(213), i64, {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__tls__handshake_s2909406275(ptr nonnull dereferenceable(212), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare i8 @sparrow__tls__is_active_s2251480440(ptr nonnull readonly dereferenceable(212))  ; SEPARATE-boundary callee
declare void @sparrow__tls__shut_down_s2909406275(ptr nonnull dereferenceable(212), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare void @sparrow__tls__free_s2356184169(ptr nonnull dereferenceable(212))  ; SEPARATE-boundary callee
declare void @sparrow__tls__close_s4137191494(ptr nonnull dereferenceable(213))  ; SEPARATE-boundary callee
declare void @sparrow__io__close_s2769315645(i64)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__consume_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__strings__adjust_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i8 0, i8 2}
!9 = !{i8 0, i8 3}
!10 = !{i32 0, i32 -2147483648}
