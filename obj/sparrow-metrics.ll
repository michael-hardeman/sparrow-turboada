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

; ---- Integer'IMAGE and Modular'IMAGE: a sign or a leading blank, then the digits ----
define linkonce_odr {ptr, ptr} @__ada_integer_image(i64 %val) uwtable {
entry:
  %buf = call ptr @__ada_sec_stack_alloc(i64 24)
  %neg = icmp slt i64 %val, 0
  %negated = sub i64 0, %val
  %mag = select i1 %neg, i64 %negated, i64 %val  ; magnitude, read unsigned
  br label %digit
digit:
  %rest = phi i64 [ %mag, %entry ], [ %quotient, %digit ]
  %above = phi i64 [ 24, %entry ], [ %at, %digit ]
  %at = sub i64 %above, 1
  %digit_value = urem i64 %rest, 10
  %quotient = udiv i64 %rest, 10
  %digit_byte = trunc i64 %digit_value to i8
  %digit_char = add i8 %digit_byte, 48  ; '0'
  %digit_slot = getelementptr inbounds i8, ptr %buf, i64 %at
  store i8 %digit_char, ptr %digit_slot
  %last_digit = icmp eq i64 %quotient, 0
  br i1 %last_digit, label %sign, label %digit
sign:
  %start_at = sub i64 %at, 1
  %sign_char = select i1 %neg, i8 45, i8 32  ; '-' or ' '
  %start = getelementptr inbounds i8, ptr %buf, i64 %start_at
  store i8 %sign_char, ptr %start
  %len64 = sub i64 24, %start_at
  %len_bt = trunc i64 %len64 to i32
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %len_bt, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %start, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
}

; Exception identity globals
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__metrics__invalid_metric = linkonce_odr constant [31 x i8] c"SPARROW.METRICS.INVALID_METRIC\00"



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

  ; [sparrow-metrics.ads:21:4]
  ; CONST No_Labels : {ptr, ptr}
@sparrow__metrics__no_labels.data = linkonce_odr constant [0 x i8] c""
@sparrow__metrics__no_labels.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 0 }
@sparrow__metrics__no_labels = linkonce_odr constant {ptr, ptr} { ptr @sparrow__metrics__no_labels.data, ptr @sparrow__metrics__no_labels.bounds }
  ; [sparrow-metrics.ads:35:4]
  ; [sparrow-metrics.ads:45:4]
  ; [sparrow-metrics.ads:58:4]
  ; CONST Latency_Bounds : {ptr, ptr}
@sparrow__metrics__latency_bounds.data = linkonce_odr global [11 x double] zeroinitializer
@sparrow__metrics__latency_bounds.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 11 }
@sparrow__metrics__latency_bounds = linkonce_odr constant {ptr, ptr} { ptr @sparrow__metrics__latency_bounds.data, ptr @sparrow__metrics__latency_bounds.bounds }
  ; [sparrow-metrics.ads:61:4]
  ; [sparrow-metrics.ads:78:4]
  ; CONST Text_Media_Type : {ptr, ptr}
@sparrow__metrics__text_media_type.data = linkonce_odr constant [40 x i8] c"text/plain; version=0.0.4; charset=utf-8"
@sparrow__metrics__text_media_type.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 40 }
@sparrow__metrics__text_media_type = linkonce_odr constant {ptr, ptr} { ptr @sparrow__metrics__text_media_type.data, ptr @sparrow__metrics__text_media_type.bounds }
  ; [sparrow-metrics.ads:82:4]
  ; CONST Max_Families : i32
  ; [sparrow-metrics.ads:83:4]
  ; CONST Max_Series : i32
  ; [sparrow-metrics.ads:84:4]
  ; CONST Max_Cells : i32
  ; [sparrow-metrics.ads:103:4]
  ; CONST No_Counter : ptr
@sparrow__metrics__no_counter = global [4 x i8] zeroinitializer, align 8
  ; [sparrow-metrics.ads:104:4]
  ; CONST No_Gauge : ptr
@sparrow__metrics__no_gauge = global [4 x i8] zeroinitializer, align 8
  ; [sparrow-metrics.ads:105:4]
  ; CONST No_Histogram : ptr
@sparrow__metrics__no_histogram = global [8 x i8] zeroinitializer, align 8
  ; [sparrow-metrics.adb:29:4]
  ; VAR Families : ptr
@sparrow__metrics__families = global [256 x [49 x i8]] zeroinitializer, align 4
  ; [sparrow-metrics.adb:30:4]
  ; VAR Series_Table : ptr
@sparrow__metrics__series_table = global [4096 x [24 x i8]] zeroinitializer, align 4
  ; [sparrow-metrics.adb:31:4]
  ; VAR Cells : ptr
@sparrow__metrics__cells = global [32768 x i64] zeroinitializer, align 4
  ; [sparrow-metrics.adb:33:4]
  ; VAR Family_Total : i32
@sparrow__metrics__family_total = global i32 0
  ; [sparrow-metrics.adb:34:4]
  ; VAR Series_Total : i32
@sparrow__metrics__series_total = global i32 0
  ; [sparrow-metrics.adb:35:4]
  ; VAR Cell_Total : i32
@sparrow__metrics__cell_total = global i32 0

; ============================================================
; FUNCTION Valid_Name
  ; [sparrow-metrics.adb:40:4]
; ============================================================
define i8 @sparrow__metrics__valid_name_s3688185763({ptr, ptr} %p0, i8 %p1) {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %name_s12090 = alloca {ptr, ptr}
  %index_s12095 = alloca i32  ; loop parameter
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %name_s12090
  %colons_s12091 = getelementptr i8, ptr %__frame_base, i64 0
  store i8 %p1, ptr %colons_s12091
  store i1 true, ptr @allowed_s12092.elab  ; Allowed body elaborated
  ; [sparrow-metrics.adb:45:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %name_s12090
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
  %t19 = icmp eq i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L4, label %L5  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L4:
  ; [sparrow-metrics.adb:46:10]
  ; RETURN from Valid_Name
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L5:
  br label %L3
  ; -- END IF
L3:
  ; [sparrow-metrics.adb:48:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t24 = load {ptr, ptr}, ptr %name_s12090
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.27, %a1.last.29
  br i1 %Index.range.null, label %L9, label %L6, !prof !5  ; -> loop.exit / loop.init
L6:
  store i32 %a1.first.27, ptr %index_s12095
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L7
L7:
  %t32 = load i32, ptr %index_s12095
  ; [sparrow-metrics.adb:49:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Allowed (function)
  ; apply Name (symbol)
  %t33 = load {ptr, ptr}, ptr %name_s12090
  %a.data = extractvalue {ptr, ptr} %t33, 0
  %a.bounds.35 = extractvalue {ptr, ptr} %t33, 1
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 0
  %a1.first.37 = load i32, ptr %a1.first.addr.36
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.39 = load i32, ptr %a1.last.addr.38
  %t40 = load i32, ptr %index_s12095, !range !7
  %t41 = sext i32 %t40 to i64
  %t42 = sext i32 %a1.first.37 to i64
  %elt.offset = sub nsw i64 %t41, %t42  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t48 = zext i8 %a.elt to i32
  %t49 = icmp sge i32 %t48, 0
  %t50 = icmp sle i32 %t48, 255
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L12, label %L11, !prof !1
L11:
  br label %L13
L13:
  %t52 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t52)  ; bound check
  unreachable
L12:
  %t53 = load i32, ptr %index_s12095, !range !7
  %t55 = load {ptr, ptr}, ptr %name_s12090
  %a.bounds.56 = extractvalue {ptr, ptr} %t55, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %t59 = icmp eq i32 %t53, %a1.first.58
  %t60 = zext i1 %t59 to i8
  %t61 = call i8 @allowed_s12092(ptr %__frame_base, i8 %a.elt, i8 %t60)
  %t63 = icmp ne i8 %t61, 0
  %t64 = xor i1 %t63, 1
  %t62 = zext i1 %t64 to i8
  %t65 = icmp ne i8 %t62, 0
  br i1 %t65, label %L14, label %L15  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L14:
  ; [sparrow-metrics.adb:50:13]
  ; RETURN from Valid_Name
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L15:
  br label %L10
  ; -- END IF
L10:
  br label %L8
L8:
  %Index.at.last = icmp eq i32 %t32, %a1.last.29
  br i1 %Index.at.last, label %L9, label %L16  ; -> loop.exit / loop.inc
L16:
  %t68 = add nsw i32 %t32, 1
  store i32 %t68, ptr %index_s12095
  br label %L7
L9:
  ; [sparrow-metrics.adb:53:7]
  ; RETURN from Valid_Name
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
}


; ============================================================
; FUNCTION Allowed (nested)
  ; [sparrow-metrics.adb:41:7]
; ============================================================
define internal i8 @allowed_s12092(ptr %__parent_frame, i8 %p0, i8 %p1) inlinehint nounwind uwtable {
entry:
  %item_s12093 = alloca i8
  %first_s12094 = alloca i8
  %t6 = alloca i1  ; membership choices
  %__frame.colons_s12091 = getelementptr i8, ptr %__parent_frame, i64 0
  store i8 %p0, ptr %item_s12093
  store i8 %p1, ptr %first_s12094
  ; [sparrow-metrics.adb:43:10]
  ; RETURN from Allowed
  %t5 = load i8, ptr %item_s12093
  store i1 true, ptr %t6
  %t7 = add i8 0, 97
  %t8 = add i8 0, 122
  %t9 = zext i8 %t5 to i32
  %t10 = zext i8 %t7 to i32
  %t11 = zext i8 %t8 to i32
  %t12 = icmp sge i32 %t9, %t10
  %t13 = icmp sle i32 %t9, %t11
  %t14 = and i1 %t12, %t13
  %t15 = xor i1 %t14, 1
  %t16 = load i1, ptr %t6
  %t17 = and i1 %t16, %t15
  store i1 %t17, ptr %t6
  %t18 = load i1, ptr %t6
  br i1 %t18, label %L20, label %L19  ; try the next choice while none has matched
L20:
  %t19 = add i8 0, 65
  %t20 = add i8 0, 90
  %t21 = zext i8 %t5 to i32
  %t22 = zext i8 %t19 to i32
  %t23 = zext i8 %t20 to i32
  %t24 = icmp sge i32 %t21, %t22
  %t25 = icmp sle i32 %t21, %t23
  %t26 = and i1 %t24, %t25
  %t27 = xor i1 %t26, 1
  %t28 = load i1, ptr %t6
  %t29 = and i1 %t28, %t27
  store i1 %t29, ptr %t6
  %t30 = load i1, ptr %t6
  br i1 %t30, label %L21, label %L19  ; try the next choice while none has matched
L21:
  %t31 = add i8 0, 95
  %t32 = icmp eq i8 %t5, %t31
  %t33 = xor i1 %t32, 1
  %t34 = load i1, ptr %t6
  %t35 = and i1 %t34, %t33
  store i1 %t35, ptr %t6
  br label %L19
L19:
  %t36 = load i1, ptr %t6
  %t37 = xor i1 %t36, 1
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Lorelse_check24
Lorelse_check24:
  br i1 %t39, label %Lorelse_done23, label %Lorelse_right22
Lorelse_right22:
  %t40 = load i8, ptr %__frame.colons_s12091
  %t41 = icmp ne i8 %t40, 0
  br label %Landthen_check27
Landthen_check27:
  br i1 %t41, label %Landthen_right25, label %Landthen_done26
Landthen_right25:
  %t42 = load i8, ptr %item_s12093
  %t43 = add i8 0, 58
  %t44 = icmp eq i8 %t42, %t43
  %t45 = zext i1 %t44 to i8
  %t46 = icmp ne i8 %t45, 0
  br label %Landthen_merge28
Landthen_merge28:
  br label %Landthen_done26
Landthen_done26:
  %t47 = phi i1 [ false, %Landthen_check27 ], [ %t46, %Landthen_merge28 ]
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Lorelse_merge29
Lorelse_merge29:
  br label %Lorelse_done23
Lorelse_done23:
  %t50 = phi i1 [ true, %Lorelse_check24 ], [ %t49, %Lorelse_merge29 ]
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br label %Lorelse_check32
Lorelse_check32:
  br i1 %t52, label %Lorelse_done31, label %Lorelse_right30
Lorelse_right30:
  %t53 = load i8, ptr %first_s12094, !range !8
  %t55 = icmp ne i8 %t53, 0
  %t56 = xor i1 %t55, 1
  %t54 = zext i1 %t56 to i8
  %t57 = icmp ne i8 %t54, 0
  br label %Landthen_check35
Landthen_check35:
  br i1 %t57, label %Landthen_right33, label %Landthen_done34
Landthen_right33:
  %t58 = load i8, ptr %item_s12093
  %t59 = add i8 0, 48
  %t60 = add i8 0, 57
  %t61 = zext i8 %t58 to i32
  %t62 = zext i8 %t59 to i32
  %t63 = zext i8 %t60 to i32
  %t64 = icmp sge i32 %t61, %t62
  %t65 = icmp sle i32 %t61, %t63
  %t66 = and i1 %t64, %t65
  %t67 = zext i1 %t66 to i8
  %t68 = icmp ne i8 %t67, 0
  br label %Landthen_merge36
Landthen_merge36:
  br label %Landthen_done34
Landthen_done34:
  %t69 = phi i1 [ false, %Landthen_check35 ], [ %t68, %Landthen_merge36 ]
  %t70 = zext i1 %t69 to i8
  %t71 = icmp ne i8 %t70, 0
  br label %Lorelse_merge37
Lorelse_merge37:
  br label %Lorelse_done31
Lorelse_done31:
  %t72 = phi i1 [ true, %Lorelse_check32 ], [ %t71, %Lorelse_merge37 ]
  %t73 = zext i1 %t72 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t73
}


; ============================================================
; FUNCTION Escaped
  ; [sparrow-metrics.adb:57:4]
; ============================================================
define {ptr, ptr} @sparrow__metrics__escaped_s2889411810({ptr, ptr} %p0, i8 %p1) {
entry:
  %text_s12097 = alloca {ptr, ptr}
  %quote_s12098 = alloca i8
  %result_s12099 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %last_s12100 = alloca i32
  %item__component_s12101 = alloca ptr  ; the component this iteration names
  %t57 = alloca i64  ; which component the iteration is at
  %ss.mark = alloca { ptr, i64, i64 }
  %t142 = alloca i8
  %t151 = alloca i8
  %a.bounds.slot.356 = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12097
  store i8 %p1, ptr %quote_s12098
  ; [sparrow-metrics.adb:58:7]
  ; VAR Result : {ptr, ptr}
  %t5 = add i32 0, 2
  %t7 = load {ptr, ptr}, ptr %text_s12097
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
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
  %t20 = sext i32 %t5 to i64
  %t21 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t20, i64 %t18)
  %t22 = extractvalue {i64, i1} %t21, 0
  %t23 = extractvalue {i64, i1} %t21, 1
  br i1 %t23, label %L40, label %L41, !prof !0
L40:
  br label %L42
L42:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; arithmetic overflow
  unreachable
L41:
  %t26 = trunc i64 %t22 to i32
  %t29 = icmp slt i32 1, 1
  %t30 = icmp sgt i32 %t26, 2147483647
  %t31 = or i1 %t29, %t30
  %t32 = icmp sle i32 1, %t26
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L43, label %L44, !prof !0
L43:
  br label %L42  ; index range not compatible with index subtype
L44:
  %t35 = trunc i64 %t22 to i32
  %t36 = sext i32 1 to i64
  %t37 = sext i32 %t35 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = mul i64 %t41, 1
  %t43 = icmp ugt i64 %t42, 2147483647
  br i1 %t43, label %L45, label %L46, !prof !0
L45:
  br label %L47
L47:
  %t44 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t44)  ; array object size exceeds INTEGER range
  unreachable
L46:
  %stack.now.45 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.46 = ptrtoint ptr %stack.now.45 to i64
  %frame.reaches = sub i64 %stack.now.addr.46, %t42  ; where this frame reaches
  %stack.floor.48 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.49 = icmp ugt i64 %frame.reaches, %stack.floor.48
  br i1 %stack.fits.49, label %L49, label %L48, !prof !1  ; stack extent probe
L48:
  call void @__ada_stack_check(i64 %t42)  ; storage exhaustion check
  br label %L49
L49:
  %t50 = alloca i8, i64 %t42, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t50)
  %a1.first.addr.52 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.52
  %a1.last.addr.53 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t35, ptr %a1.last.addr.53
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t50, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12099
  ; [sparrow-metrics.adb:59:7]
  ; VAR Last : i32
  %t56 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t56, ptr %last_s12100
  ; [sparrow-metrics.adb:61:7]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t58 = load {ptr, ptr}, ptr %text_s12097
  %a.data = extractvalue {ptr, ptr} %t58, 0
  %a.bounds.60 = extractvalue {ptr, ptr} %t58, 1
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
  %Item.last = sub i64 %t70, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 %t70, 0
  br i1 %Item.none, label %L53, label %L50, !prof !5  ; -> loop.exit / loop.init
L50:
  store i64 0, ptr %t57
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L51
L51:
  %t75 = load i64, ptr %t57
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t75  ; &A (I)
  store ptr %a.elt.addr, ptr %item__component_s12101  ; the component this iteration names
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-metrics.adb:62:10]
  ; IF statement
  ; -- evaluate condition
  %t80 = load ptr, ptr %item__component_s12101  ; renamed address
  %t79 = load i8, ptr %t80
  %t81 = add i8 0, 92
  %t82 = icmp eq i8 %t79, %t81
  %t83 = zext i1 %t82 to i8
  %t84 = icmp ne i8 %t83, 0
  br label %Lorelse_check57
Lorelse_check57:
  br i1 %t84, label %Lorelse_done56, label %Lorelse_right55
Lorelse_right55:
  %t85 = load i8, ptr %quote_s12098, !range !8
  %t86 = icmp ne i8 %t85, 0
  br label %Landthen_check60
Landthen_check60:
  br i1 %t86, label %Landthen_right58, label %Landthen_done59
Landthen_right58:
  %t88 = load ptr, ptr %item__component_s12101  ; renamed address
  %t87 = load i8, ptr %t88
  %t89 = add i8 0, 34
  %t90 = icmp eq i8 %t87, %t89
  %t91 = zext i1 %t90 to i8
  %t92 = icmp ne i8 %t91, 0
  br label %Landthen_merge61
Landthen_merge61:
  br label %Landthen_done59
Landthen_done59:
  %t93 = phi i1 [ false, %Landthen_check60 ], [ %t92, %Landthen_merge61 ]
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Lorelse_merge62
Lorelse_merge62:
  br label %Lorelse_done56
Lorelse_done56:
  %t96 = phi i1 [ true, %Lorelse_check57 ], [ %t95, %Lorelse_merge62 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br i1 %t98, label %L63, label %L64  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L63:
  ; [sparrow-metrics.adb:63:13]
  ; ASSIGN indexed/slice :=
  %t99 = load {ptr, ptr}, ptr %result_s12099
  %a.data.100 = extractvalue {ptr, ptr} %t99, 0
  %a.bounds.101 = extractvalue {ptr, ptr} %t99, 1
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.101, i32 0
  %a1.first.103 = load i32, ptr %a1.first.addr.102
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.101, i32 1
  %a1.last.105 = load i32, ptr %a1.last.addr.104
  %t106 = load i32, ptr %last_s12100, !range !9
  %t107 = add i32 0, 1
  %t109 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t106, i32 %t107)
  %t110 = extractvalue {i32, i1} %t109, 0
  %t111 = extractvalue {i32, i1} %t109, 1
  br i1 %t111, label %L65, label %L66, !prof !0
L65:
  br label %L42  ; arithmetic overflow
L66:
  %t112 = load i32, ptr %last_s12100, !range !9
  %t113 = add i32 0, 2
  %t115 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t112, i32 %t113)
  %t116 = extractvalue {i32, i1} %t115, 0
  %t117 = extractvalue {i32, i1} %t115, 1
  br i1 %t117, label %L67, label %L68, !prof !0
L67:
  br label %L42  ; arithmetic overflow
L68:
  %t118 = sext i32 %t110 to i64
  %t119 = sext i32 %t116 to i64
  %t120 = sext i32 %a1.first.103 to i64
  %t121 = sext i32 %a1.last.105 to i64
  %t122 = icmp slt i64 %t118, %t120
  %t123 = icmp sgt i64 %t118, %t121
  %t124 = or i1 %t122, %t123
  %t125 = icmp slt i64 %t119, %t120
  %t126 = or i1 %t124, %t125
  %t127 = icmp sgt i64 %t119, %t121
  %t128 = or i1 %t126, %t127
  %t129 = icmp sle i64 %t118, %t119
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L69, label %L70, !prof !0
L69:
  br label %L42  ; slice bound outside array
L70:
  %t131 = sub i64 %t118, %t120  ; slice start - array low
  %t132 = sext i64 %t118 to i128
  %t133 = sext i64 %t119 to i128
  %t134 = sub i128 %t133, %t132
  %t135 = add i128 %t134, 1
  %t136 = icmp sgt i128 %t132, %t133
  %t137 = select i1 %t136, i128 0, i128 %t135
  %t138 = trunc i128 %t137 to i64
  %t139 = add i8 0, 92
  %t141 = load ptr, ptr %item__component_s12101  ; renamed address
  %t140 = load i8, ptr %t141
  store i8 %t139, ptr %t142
  %fat.data.143 = insertvalue {ptr, ptr} undef, ptr %t142, 0
  %fat.144 = insertvalue {ptr, ptr} %fat.data.143, ptr @.bnd1, 1
  %a.bounds.145 = extractvalue {ptr, ptr} %fat.144, 1
  %a1.first.addr.146 = getelementptr inbounds i32, ptr %a.bounds.145, i32 0
  %a1.first.147 = load i32, ptr %a1.first.addr.146
  %a1.last.addr.148 = getelementptr inbounds i32, ptr %a.bounds.145, i32 1
  %a1.last.149 = load i32, ptr %a1.last.addr.148
  %a.data.150 = extractvalue {ptr, ptr} %fat.144, 0
  store i8 %t140, ptr %t151
  %fat.data.152 = insertvalue {ptr, ptr} undef, ptr %t151, 0
  %fat.153 = insertvalue {ptr, ptr} %fat.data.152, ptr @.bnd2, 1
  %a.bounds.154 = extractvalue {ptr, ptr} %fat.153, 1
  %a1.first.addr.155 = getelementptr inbounds i32, ptr %a.bounds.154, i32 0
  %a1.first.156 = load i32, ptr %a1.first.addr.155
  %a1.last.addr.157 = getelementptr inbounds i32, ptr %a.bounds.154, i32 1
  %a1.last.158 = load i32, ptr %a1.last.addr.157
  %a.data.159 = extractvalue {ptr, ptr} %fat.153, 0
  %t160 = sext i32 %a1.first.147 to i64
  %t161 = sext i32 %a1.last.149 to i64
  %t162 = sub i64 %t161, %t160
  %t163 = add i64 %t162, 1
  %t164 = icmp sgt i64 %t160, %t161
  %t165 = select i1 %t164, i64 0, i64 %t163
  %t166 = sext i32 %a1.first.156 to i64
  %t167 = sext i32 %a1.last.158 to i64
  %t168 = sub i64 %t167, %t166
  %t169 = add i64 %t168, 1
  %t170 = icmp sgt i64 %t166, %t167
  %t171 = select i1 %t170, i64 0, i64 %t169
  %t172 = add i64 %t165, %t171
  %t174 = sext i32 1 to i64
  %t175 = add i64 %t174, %t172
  %t176 = sub i64 %t175, 1  ; low + total_len - 1
  %t177 = icmp ne i64 %t172, 0
  %t179 = sext i32 2147483647 to i64
  %t180 = icmp sgt i64 %t176, %t179
  %t181 = and i1 %t180, %t177  ; upper-bound check (non-null result)
  br i1 %t181, label %L71, label %L72, !prof !0
L71:
  br label %L42  ; catenation result upper bound exceeds index subtype
L72:
  %a.block.bytes = add i64 %t172, 8  ; bounds and elements together
  %a.bounds.183 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.184 = getelementptr i8, ptr %a.bounds.183, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.184, ptr %a.data.150, i64 %t165, i1 false)
  %t185 = getelementptr i8, ptr %a.data.184, i64 %t165
  call void @llvm.memcpy.p0.p0.i64(ptr %t185, ptr %a.data.159, i64 %t171, i1 false)
  %t186 = trunc i64 %t176 to i32
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.183, i32 0
  store i32 1, ptr %a1.first.addr.187
  %a1.last.addr.188 = getelementptr inbounds i32, ptr %a.bounds.183, i32 1
  store i32 %t186, ptr %a1.last.addr.188
  %fat.data.189 = insertvalue {ptr, ptr} undef, ptr %a.data.184, 0
  %fat.190 = insertvalue {ptr, ptr} %fat.data.189, ptr %a.bounds.183, 1
  %a.data.192 = extractvalue {ptr, ptr} %fat.190, 0
  %a.bounds.194 = extractvalue {ptr, ptr} %fat.190, 1
  %a1.first.addr.195 = getelementptr inbounds i32, ptr %a.bounds.194, i32 0
  %a1.first.196 = load i32, ptr %a1.first.addr.195
  %a1.last.addr.197 = getelementptr inbounds i32, ptr %a.bounds.194, i32 1
  %a1.last.198 = load i32, ptr %a1.last.addr.197
  %t199 = sext i32 %a1.first.196 to i64
  %t200 = sext i32 %a1.last.198 to i64
  %t201 = sub i64 %t200, %t199
  %t202 = add i64 %t201, 1
  %t203 = icmp sgt i64 %t199, %t200
  %t204 = select i1 %t203, i64 0, i64 %t202
  %t205 = icmp ne i64 %t204, %t138
  br i1 %t205, label %L73, label %L74, !prof !0
L73:
  br label %L42  ; length check failed
L74:
  %a.elt.addr.206 = getelementptr inbounds [1 x i8], ptr %a.data.100, i64 %t131  ; &A (component)
  %a.elt.addr.207 = getelementptr inbounds [1 x i8], ptr %a.data.192, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.206, ptr %a.elt.addr.207, i64 %t138, i1 false)
  ; [sparrow-metrics.adb:64:13]
  ; ASSIGN Last :=
  %t208 = load i32, ptr %last_s12100, !range !9
  %t209 = add i32 0, 2
  %t211 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t208, i32 %t209)
  %t212 = extractvalue {i32, i1} %t211, 0
  %t213 = extractvalue {i32, i1} %t211, 1
  br i1 %t213, label %L75, label %L76, !prof !0
L75:
  br label %L42  ; arithmetic overflow
L76:
  %t217 = icmp sge i32 %t212, 0
  %t218 = icmp sle i32 %t212, 2147483647
  %t219 = and i1 %t217, %t218
  br i1 %t219, label %L78, label %L77, !prof !1
L77:
  br label %L42  ; bound check
L78:
  store i32 %t212, ptr %last_s12100  ; assignment
  br label %L54

  ; -- ELSIF #1
  ; [sparrow-metrics.adb:65:10]
L64:
  %t221 = load ptr, ptr %item__component_s12101  ; renamed address
  %t220 = load i8, ptr %t221
  %t223 = icmp eq i8 %t220, 10
  %t224 = zext i1 %t223 to i8
  %t225 = icmp ne i8 %t224, 0
  br i1 %t225, label %L79, label %L80  ; ELSIF cond
L79:
  ; [sparrow-metrics.adb:66:13]
  ; ASSIGN indexed/slice :=
  %t226 = load {ptr, ptr}, ptr %result_s12099
  %a.data.227 = extractvalue {ptr, ptr} %t226, 0
  %a.bounds.228 = extractvalue {ptr, ptr} %t226, 1
  %a1.first.addr.229 = getelementptr inbounds i32, ptr %a.bounds.228, i32 0
  %a1.first.230 = load i32, ptr %a1.first.addr.229
  %a1.last.addr.231 = getelementptr inbounds i32, ptr %a.bounds.228, i32 1
  %a1.last.232 = load i32, ptr %a1.last.addr.231
  %t233 = load i32, ptr %last_s12100, !range !9
  %t234 = add i32 0, 1
  %t236 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t233, i32 %t234)
  %t237 = extractvalue {i32, i1} %t236, 0
  %t238 = extractvalue {i32, i1} %t236, 1
  br i1 %t238, label %L81, label %L82, !prof !0
L81:
  br label %L42  ; arithmetic overflow
L82:
  %t239 = load i32, ptr %last_s12100, !range !9
  %t240 = add i32 0, 2
  %t242 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t239, i32 %t240)
  %t243 = extractvalue {i32, i1} %t242, 0
  %t244 = extractvalue {i32, i1} %t242, 1
  br i1 %t244, label %L83, label %L84, !prof !0
L83:
  br label %L42  ; arithmetic overflow
L84:
  %t245 = sext i32 %t237 to i64
  %t246 = sext i32 %t243 to i64
  %t247 = sext i32 %a1.first.230 to i64
  %t248 = sext i32 %a1.last.232 to i64
  %t249 = icmp slt i64 %t245, %t247
  %t250 = icmp sgt i64 %t245, %t248
  %t251 = or i1 %t249, %t250
  %t252 = icmp slt i64 %t246, %t247
  %t253 = or i1 %t251, %t252
  %t254 = icmp sgt i64 %t246, %t248
  %t255 = or i1 %t253, %t254
  %t256 = icmp sle i64 %t245, %t246
  %t257 = and i1 %t255, %t256
  br i1 %t257, label %L85, label %L86, !prof !0
L85:
  br label %L42  ; slice bound outside array
L86:
  %t258 = sub i64 %t245, %t247  ; slice start - array low
  %t259 = sext i64 %t245 to i128
  %t260 = sext i64 %t246 to i128
  %t261 = sub i128 %t260, %t259
  %t262 = add i128 %t261, 1
  %t263 = icmp sgt i128 %t259, %t260
  %t264 = select i1 %t263, i128 0, i128 %t262
  %t265 = trunc i128 %t264 to i64
  %t266 = getelementptr [2 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.267 = insertvalue {ptr, ptr} undef, ptr %t266, 0
  %fat.268 = insertvalue {ptr, ptr} %fat.data.267, ptr @.bnd3, 1
  %a.data.270 = extractvalue {ptr, ptr} %fat.268, 0
  %a.bounds.272 = extractvalue {ptr, ptr} %fat.268, 1
  %a1.first.addr.273 = getelementptr inbounds i32, ptr %a.bounds.272, i32 0
  %a1.first.274 = load i32, ptr %a1.first.addr.273
  %a1.last.addr.275 = getelementptr inbounds i32, ptr %a.bounds.272, i32 1
  %a1.last.276 = load i32, ptr %a1.last.addr.275
  %t277 = sext i32 %a1.first.274 to i64
  %t278 = sext i32 %a1.last.276 to i64
  %t279 = sub i64 %t278, %t277
  %t280 = add i64 %t279, 1
  %t281 = icmp sgt i64 %t277, %t278
  %t282 = select i1 %t281, i64 0, i64 %t280
  %t283 = icmp ne i64 %t282, %t265
  br i1 %t283, label %L87, label %L88, !prof !0
L87:
  br label %L42  ; length check failed
L88:
  %a.elt.addr.284 = getelementptr inbounds [1 x i8], ptr %a.data.227, i64 %t258  ; &A (component)
  %a.elt.addr.285 = getelementptr inbounds [1 x i8], ptr %a.data.270, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.284, ptr %a.elt.addr.285, i64 %t265, i1 false)
  ; [sparrow-metrics.adb:67:13]
  ; ASSIGN Last :=
  %t286 = load i32, ptr %last_s12100, !range !9
  %t287 = add i32 0, 2
  %t289 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t286, i32 %t287)
  %t290 = extractvalue {i32, i1} %t289, 0
  %t291 = extractvalue {i32, i1} %t289, 1
  br i1 %t291, label %L89, label %L90, !prof !0
L89:
  br label %L42  ; arithmetic overflow
L90:
  %t295 = icmp sge i32 %t290, 0
  %t296 = icmp sle i32 %t290, 2147483647
  %t297 = and i1 %t295, %t296
  br i1 %t297, label %L92, label %L91, !prof !1
L91:
  br label %L42  ; bound check
L92:
  store i32 %t290, ptr %last_s12100  ; assignment
  br label %L54
L80:
  ; -- ELSE branch
  ; [sparrow-metrics.adb:69:13]
  ; ASSIGN Last :=
  %t298 = load i32, ptr %last_s12100, !range !9
  %t299 = add i32 0, 1
  %t301 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t298, i32 %t299)
  %t302 = extractvalue {i32, i1} %t301, 0
  %t303 = extractvalue {i32, i1} %t301, 1
  br i1 %t303, label %L93, label %L94, !prof !0
L93:
  br label %L42  ; arithmetic overflow
L94:
  %t307 = icmp sge i32 %t302, 0
  %t308 = icmp sle i32 %t302, 2147483647
  %t309 = and i1 %t307, %t308
  br i1 %t309, label %L96, label %L95, !prof !1
L95:
  br label %L42  ; bound check
L96:
  store i32 %t302, ptr %last_s12100  ; assignment
  ; [sparrow-metrics.adb:70:13]
  ; ASSIGN indexed/slice :=
  %t310 = load {ptr, ptr}, ptr %result_s12099
  %a.data.311 = extractvalue {ptr, ptr} %t310, 0
  %a.bounds.312 = extractvalue {ptr, ptr} %t310, 1
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.312, i32 0
  %a1.first.314 = load i32, ptr %a1.first.addr.313
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.312, i32 1
  %a1.last.316 = load i32, ptr %a1.last.addr.315
  %t317 = load i32, ptr %last_s12100, !range !9
  %a.last = sext i32 %t317 to i64
  %t319 = sext i32 %a1.first.314 to i64
  %t320 = sext i32 %a1.last.316 to i64
  %index.offset = sub i64 %a.last, %t319  ; index - first
  %t322 = sub i64 %t320, %t319
  %t323 = add i64 %t322, 1
  %t324 = icmp slt i64 %t323, 1
  %index.room = select i1 %t324, i64 0, i64 %t323  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L97, label %L98, !prof !0
L97:
  br label %L42  ; index check failed
L98:
  %t327 = sext i32 %t317 to i64
  %t328 = sext i32 %a1.first.314 to i64
  %elt.offset = sub nsw i64 %t327, %t328  ; index - A'FIRST
  %a.elt.addr.330 = getelementptr inbounds i8, ptr %a.data.311, i64 %elt.offset  ; &A (I)
  %t332 = load ptr, ptr %item__component_s12101  ; renamed address
  %t331 = load i8, ptr %t332
  ; bound check omitted: the operands confine the value to Char
  store i8 %t331, ptr %a.elt.addr.330  ; assignment
  br label %L54
  ; -- END IF
L54:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L52
L52:
  %t334 = icmp eq i64 %t75, %Item.last
  br i1 %t334, label %L53, label %L99  ; -> loop.exit / loop.inc
L99:
  %t335 = add nsw i64 %t75, 1
  store i64 %t335, ptr %t57
  br label %L51
L53:
  ; [sparrow-metrics.adb:73:7]
  ; RETURN from Escaped
  ; apply Result (symbol)
  %t336 = load {ptr, ptr}, ptr %result_s12099
  %a.data.337 = extractvalue {ptr, ptr} %t336, 0
  %a.bounds.338 = extractvalue {ptr, ptr} %t336, 1
  %a1.first.addr.339 = getelementptr inbounds i32, ptr %a.bounds.338, i32 0
  %a1.first.340 = load i32, ptr %a1.first.addr.339
  %a1.last.addr.341 = getelementptr inbounds i32, ptr %a.bounds.338, i32 1
  %a1.last.342 = load i32, ptr %a1.last.addr.341
  %t343 = add i32 0, 1
  %t344 = load i32, ptr %last_s12100, !range !9
  %t345 = icmp slt i32 %t343, %a1.first.340
  %t346 = icmp sgt i32 %t343, %a1.last.342
  %t347 = or i1 %t345, %t346
  %t348 = icmp slt i32 %t344, %a1.first.340
  %t349 = or i1 %t347, %t348
  %t350 = icmp sgt i32 %t344, %a1.last.342
  %t351 = or i1 %t349, %t350
  %t352 = icmp sle i32 %t343, %t344
  %t353 = and i1 %t351, %t352
  br i1 %t353, label %L100, label %L101, !prof !0
L100:
  br label %L42  ; slice bound outside array
L101:
  %t354 = sub i32 %t343, %a1.first.340
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.337, i32 %t354  ; &A (slice'FIRST)
  %a1.first.addr.357 = getelementptr inbounds i32, ptr %a.bounds.slot.356, i32 0
  store i32 %t343, ptr %a1.first.addr.357
  %a1.last.addr.358 = getelementptr inbounds i32, ptr %a.bounds.slot.356, i32 1
  store i32 %t344, ptr %a1.last.addr.358
  %fat.data.359 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.360 = insertvalue {ptr, ptr} %fat.data.359, ptr %a.bounds.slot.356, 1
  %a.data.361 = extractvalue {ptr, ptr} %fat.360, 0
  %a.bounds.362 = extractvalue {ptr, ptr} %fat.360, 1
  %a1.first.addr.363 = getelementptr inbounds i32, ptr %a.bounds.362, i32 0
  %a1.first.364 = load i32, ptr %a1.first.addr.363
  %a1.last.addr.365 = getelementptr inbounds i32, ptr %a.bounds.362, i32 1
  %a1.last.366 = load i32, ptr %a1.last.addr.365
  %t367 = sext i32 %a1.first.364 to i64
  %t368 = sext i32 %a1.last.366 to i64
  %t369 = sub i64 %t368, %t367
  %t370 = add i64 %t369, 1
  %t371 = icmp sgt i64 %t367, %t368
  %t372 = select i1 %t371, i64 0, i64 %t370
  %t373 = mul i64 %t372, 1
  %a.block.bytes.374 = add i64 %t373, 8  ; bounds and elements together
  %a.bounds.375 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.374)
  %a.data.376 = getelementptr i8, ptr %a.bounds.375, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.375, ptr %a.bounds.362, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.376, ptr %a.data.361, i64 %t373, i1 false)
  %fat.data.377 = insertvalue {ptr, ptr} undef, ptr %a.data.376, 0
  %fat.378 = insertvalue {ptr, ptr} %fat.data.377, ptr %a.bounds.375, 1
  ret {ptr, ptr} %fat.378
}


; ============================================================
; FUNCTION Label
  ; [sparrow-metrics.adb:76:4]
; ============================================================
define {ptr, ptr} @sparrow__metrics__label_s3370258454({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %name_s12103 = alloca {ptr, ptr}
  %value_s12104 = alloca {ptr, ptr}
  %t44 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L103, label %L102, !prof !1  ; stack extent probe
L102:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L103
L103:
  store {ptr, ptr} %p0, ptr %name_s12103
  store {ptr, ptr} %p1, ptr %value_s12104
  ; [sparrow-metrics.adb:77:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Valid_Name (function)
  %t5 = load {ptr, ptr}, ptr %name_s12103
  %t7 = call i8 @sparrow__metrics__valid_name_s3688185763({ptr, ptr} %t5, i8 0)
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br label %Lorelse_check107
Lorelse_check107:
  br i1 %t11, label %Lorelse_done106, label %Lorelse_right105
Lorelse_right105:
  %t12 = load {ptr, ptr}, ptr %name_s12103
  %t13 = getelementptr [2 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = sext i32 %a1.first to i64
  %t22 = sext i32 %a1.last to i64
  %t23 = sub i64 %t22, %t21
  %t24 = add i64 %t23, 1
  %t25 = icmp sgt i64 %t21, %t22
  %t26 = select i1 %t25, i64 0, i64 %t24
  %a.bounds.27 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.28 = getelementptr inbounds i32, ptr %a.bounds.27, i32 0
  %a1.first.29 = load i32, ptr %a1.first.addr.28
  %a1.last.addr.30 = getelementptr inbounds i32, ptr %a.bounds.27, i32 1
  %a1.last.31 = load i32, ptr %a1.last.addr.30
  %t32 = sext i32 %a1.first.29 to i64
  %t33 = sext i32 %a1.last.31 to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = icmp eq i64 %t26, %t37
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.data.40 = extractvalue {ptr, ptr} %fat, 0
  %t41 = icmp eq i64 %t26, 0
  %t42 = icmp eq i64 %t37, 0
  %t43 = and i1 %t41, %t42
  store i1 %t38, ptr %t44
  br i1 %t38, label %L108, label %L109
L108:
  %t45 = call i32 @memcmp (ptr %a.data, ptr %a.data.40, i64 %t26)
  %t46 = icmp eq i32 %t45, 0
  store i1 %t46, ptr %t44
  br label %L109
L109:
  %t47 = load i1, ptr %t44
  %t48 = or i1 %t43, %t47
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br label %Lorelse_merge110
Lorelse_merge110:
  br label %Lorelse_done106
Lorelse_done106:
  %t51 = phi i1 [ true, %Lorelse_check107 ], [ %t50, %Lorelse_merge110 ]
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L111, label %L112  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L111:
  ; [sparrow-metrics.adb:78:10]
  ; RAISE sparrow__metrics__invalid_metric
  ; apply To_String (function)
  %t54 = getelementptr [12 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %t54, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr @.bnd5, 1
  %t57 = load {ptr, ptr}, ptr %name_s12103
  %t58 = getelementptr [1 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %t58, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr @.bnd6, 1
  %a.bounds.61 = extractvalue {ptr, ptr} %fat.56, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %a.data.66 = extractvalue {ptr, ptr} %fat.56, 0
  %a.bounds.67 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.67, i32 0
  %a1.first.69 = load i32, ptr %a1.first.addr.68
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.67, i32 1
  %a1.last.71 = load i32, ptr %a1.last.addr.70
  %a.data.72 = extractvalue {ptr, ptr} %t57, 0
  %a.bounds.73 = extractvalue {ptr, ptr} %fat.60, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %a.data.78 = extractvalue {ptr, ptr} %fat.60, 0
  %t79 = sext i32 %a1.first.63 to i64
  %t80 = sext i32 %a1.last.65 to i64
  %t81 = sub i64 %t80, %t79
  %t82 = add i64 %t81, 1
  %t83 = icmp sgt i64 %t79, %t80
  %t84 = select i1 %t83, i64 0, i64 %t82
  %t85 = sext i32 %a1.first.69 to i64
  %t86 = sext i32 %a1.last.71 to i64
  %t87 = sub i64 %t86, %t85
  %t88 = add i64 %t87, 1
  %t89 = icmp sgt i64 %t85, %t86
  %t90 = select i1 %t89, i64 0, i64 %t88
  %t91 = add i64 %t84, %t90
  %t92 = sext i32 %a1.first.75 to i64
  %t93 = sext i32 %a1.last.77 to i64
  %t94 = sub i64 %t93, %t92
  %t95 = add i64 %t94, 1
  %t96 = icmp sgt i64 %t92, %t93
  %t97 = select i1 %t96, i64 0, i64 %t95
  %t98 = add i64 %t91, %t97
  %t99 = icmp eq i64 %t84, 0
  %t100 = select i1 %t99, i32 %a1.first.69, i32 %a1.first.63  ; result low (null-left → right's low)
  %t101 = icmp eq i64 %t91, 0
  %t102 = select i1 %t101, i32 %a1.first.75, i32 %t100  ; result low (null-left → right's low)
  %t103 = sext i32 %t102 to i64
  %t104 = add i64 %t103, %t98
  %t105 = sub i64 %t104, 1  ; low + total_len - 1
  %t106 = sext i32 %a1.last.77 to i64
  %t107 = select i1 %t101, i64 %t106, i64 %t105  ; result high (null-left → right's high)
  %t108 = icmp ne i64 %t98, 0
  %t110 = sext i32 2147483647 to i64
  %t111 = icmp sgt i64 %t107, %t110
  %t112 = and i1 %t111, %t108  ; upper-bound check (non-null result)
  br i1 %t112, label %L113, label %L114, !prof !0
L113:
  br label %L115
L115:
  %t113 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t113)  ; catenation result upper bound exceeds index subtype
  unreachable
L114:
  %a.block.bytes = add i64 %t98, 8  ; bounds and elements together
  %a.bounds.115 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.116 = getelementptr i8, ptr %a.bounds.115, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.116, ptr %a.data.66, i64 %t84, i1 false)
  %t117 = getelementptr i8, ptr %a.data.116, i64 %t84
  call void @llvm.memcpy.p0.p0.i64(ptr %t117, ptr %a.data.72, i64 %t90, i1 false)
  %t118 = add i64 %t84, %t90  ; past operand 2
  %t119 = getelementptr i8, ptr %a.data.116, i64 %t118
  call void @llvm.memcpy.p0.p0.i64(ptr %t119, ptr %a.data.78, i64 %t97, i1 false)
  %t120 = trunc i64 %t107 to i32
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  store i32 %t102, ptr %a1.first.addr.121
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.115, i32 1
  store i32 %t120, ptr %a1.last.addr.122
  %fat.data.123 = insertvalue {ptr, ptr} undef, ptr %a.data.116, 0
  %fat.124 = insertvalue {ptr, ptr} %fat.data.123, ptr %a.bounds.115, 1
  %t125 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.124)
  call void @__ada_pend_message({ptr, ptr} %t125)
  %t126 = ptrtoint ptr @__exc.sparrow__metrics__invalid_metric to i64
  call void @__ada_raise(i64 %t126)  ; raise statement
  unreachable
L112:
  br label %L104
  ; -- END IF
L104:
  ; [sparrow-metrics.adb:80:7]
  ; RETURN from Label
  ; apply Labels (type conversion)
  %t127 = load {ptr, ptr}, ptr %name_s12103
  %t128 = getelementptr [2 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.129 = insertvalue {ptr, ptr} undef, ptr %t128, 0
  %fat.130 = insertvalue {ptr, ptr} %fat.data.129, ptr @.bnd7, 1
  ; apply Escaped (function)
  %t131 = load {ptr, ptr}, ptr %value_s12104
  %t133 = call {ptr, ptr} @sparrow__metrics__escaped_s2889411810({ptr, ptr} %t131, i8 1)
  %t134 = getelementptr [1 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.135 = insertvalue {ptr, ptr} undef, ptr %t134, 0
  %fat.136 = insertvalue {ptr, ptr} %fat.data.135, ptr @.bnd8, 1
  %a.bounds.137 = extractvalue {ptr, ptr} %t127, 1
  %a1.first.addr.138 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  %a1.first.139 = load i32, ptr %a1.first.addr.138
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %a.bounds.137, i32 1
  %a1.last.141 = load i32, ptr %a1.last.addr.140
  %a.data.142 = extractvalue {ptr, ptr} %t127, 0
  %a.bounds.143 = extractvalue {ptr, ptr} %fat.130, 1
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.143, i32 0
  %a1.first.145 = load i32, ptr %a1.first.addr.144
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.143, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %a.data.148 = extractvalue {ptr, ptr} %fat.130, 0
  %a.bounds.149 = extractvalue {ptr, ptr} %t133, 1
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.149, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.149, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %a.data.154 = extractvalue {ptr, ptr} %t133, 0
  %a.bounds.155 = extractvalue {ptr, ptr} %fat.136, 1
  %a1.first.addr.156 = getelementptr inbounds i32, ptr %a.bounds.155, i32 0
  %a1.first.157 = load i32, ptr %a1.first.addr.156
  %a1.last.addr.158 = getelementptr inbounds i32, ptr %a.bounds.155, i32 1
  %a1.last.159 = load i32, ptr %a1.last.addr.158
  %a.data.160 = extractvalue {ptr, ptr} %fat.136, 0
  %t161 = sext i32 %a1.first.139 to i64
  %t162 = sext i32 %a1.last.141 to i64
  %t163 = sub i64 %t162, %t161
  %t164 = add i64 %t163, 1
  %t165 = icmp sgt i64 %t161, %t162
  %t166 = select i1 %t165, i64 0, i64 %t164
  %t167 = sext i32 %a1.first.145 to i64
  %t168 = sext i32 %a1.last.147 to i64
  %t169 = sub i64 %t168, %t167
  %t170 = add i64 %t169, 1
  %t171 = icmp sgt i64 %t167, %t168
  %t172 = select i1 %t171, i64 0, i64 %t170
  %t173 = add i64 %t166, %t172
  %t174 = sext i32 %a1.first.151 to i64
  %t175 = sext i32 %a1.last.153 to i64
  %t176 = sub i64 %t175, %t174
  %t177 = add i64 %t176, 1
  %t178 = icmp sgt i64 %t174, %t175
  %t179 = select i1 %t178, i64 0, i64 %t177
  %t180 = add i64 %t173, %t179
  %t181 = sext i32 %a1.first.157 to i64
  %t182 = sext i32 %a1.last.159 to i64
  %t183 = sub i64 %t182, %t181
  %t184 = add i64 %t183, 1
  %t185 = icmp sgt i64 %t181, %t182
  %t186 = select i1 %t185, i64 0, i64 %t184
  %t187 = add i64 %t180, %t186
  %t188 = icmp eq i64 %t166, 0
  %t189 = select i1 %t188, i32 %a1.first.145, i32 %a1.first.139  ; result low (null-left → right's low)
  %t190 = icmp eq i64 %t173, 0
  %t191 = select i1 %t190, i32 %a1.first.151, i32 %t189  ; result low (null-left → right's low)
  %t192 = icmp eq i64 %t180, 0
  %t193 = select i1 %t192, i32 %a1.first.157, i32 %t191  ; result low (null-left → right's low)
  %t194 = sext i32 %t193 to i64
  %t195 = add i64 %t194, %t187
  %t196 = sub i64 %t195, 1  ; low + total_len - 1
  %t197 = sext i32 %a1.last.159 to i64
  %t198 = select i1 %t192, i64 %t197, i64 %t196  ; result high (null-left → right's high)
  %t199 = icmp ne i64 %t187, 0
  %t201 = sext i32 2147483647 to i64
  %t202 = icmp sgt i64 %t198, %t201
  %t203 = and i1 %t202, %t199  ; upper-bound check (non-null result)
  br i1 %t203, label %L116, label %L117, !prof !0
L116:
  br label %L115  ; catenation result upper bound exceeds index subtype
L117:
  %a.block.bytes.204 = add i64 %t187, 8  ; bounds and elements together
  %a.bounds.205 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.204)
  %a.data.206 = getelementptr i8, ptr %a.bounds.205, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.206, ptr %a.data.142, i64 %t166, i1 false)
  %t207 = getelementptr i8, ptr %a.data.206, i64 %t166
  call void @llvm.memcpy.p0.p0.i64(ptr %t207, ptr %a.data.148, i64 %t172, i1 false)
  %t208 = add i64 %t166, %t172  ; past operand 2
  %t209 = getelementptr i8, ptr %a.data.206, i64 %t208
  call void @llvm.memcpy.p0.p0.i64(ptr %t209, ptr %a.data.154, i64 %t179, i1 false)
  %t210 = add i64 %t208, %t179  ; past operand 3
  %t211 = getelementptr i8, ptr %a.data.206, i64 %t210
  call void @llvm.memcpy.p0.p0.i64(ptr %t211, ptr %a.data.160, i64 %t186, i1 false)
  %t212 = trunc i64 %t198 to i32
  %a1.first.addr.213 = getelementptr inbounds i32, ptr %a.bounds.205, i32 0
  store i32 %t193, ptr %a1.first.addr.213
  %a1.last.addr.214 = getelementptr inbounds i32, ptr %a.bounds.205, i32 1
  store i32 %t212, ptr %a1.last.addr.214
  %fat.data.215 = insertvalue {ptr, ptr} undef, ptr %a.data.206, 0
  %fat.216 = insertvalue {ptr, ptr} %fat.data.215, ptr %a.bounds.205, 1
  %a.bounds.217 = extractvalue {ptr, ptr} %fat.216, 1
  %a1.first.addr.218 = getelementptr inbounds i32, ptr %a.bounds.217, i32 0
  %a1.first.219 = load i32, ptr %a1.first.addr.218
  %a1.last.addr.220 = getelementptr inbounds i32, ptr %a.bounds.217, i32 1
  %a1.last.221 = load i32, ptr %a1.last.addr.220
  %t224 = icmp sle i32 %a1.first.219, %a1.last.221
  %t225 = icmp slt i32 %a1.first.219, 1
  %t226 = icmp sgt i32 %a1.first.219, 2147483647
  %t227 = or i1 %t225, %t226  ; low bound outside index subtype
  %t228 = icmp slt i32 %a1.last.221, 1
  %t229 = icmp sgt i32 %a1.last.221, 2147483647
  %t230 = or i1 %t228, %t229  ; high bound outside index subtype
  %t231 = or i1 %t227, %t230
  %t232 = and i1 %t224, %t231  ; non-null dim bound outside index subtype
  br i1 %t232, label %L118, label %L119, !prof !0
L118:
  br label %L115  ; array bound outside target index subtype
L119:
  %a.data.233 = extractvalue {ptr, ptr} %fat.216, 0
  %a.bounds.234 = extractvalue {ptr, ptr} %fat.216, 1
  %a1.first.addr.235 = getelementptr inbounds i32, ptr %a.bounds.234, i32 0
  %a1.first.236 = load i32, ptr %a1.first.addr.235
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.234, i32 1
  %a1.last.238 = load i32, ptr %a1.last.addr.237
  %t239 = sext i32 %a1.first.236 to i64
  %t240 = sext i32 %a1.last.238 to i64
  %t241 = sub i64 %t240, %t239
  %t242 = add i64 %t241, 1
  %t243 = icmp sgt i64 %t239, %t240
  %t244 = select i1 %t243, i64 0, i64 %t242
  %t245 = mul i64 %t244, 1
  %a.block.bytes.246 = add i64 %t245, 8  ; bounds and elements together
  %a.bounds.247 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.246)
  %a.data.248 = getelementptr i8, ptr %a.bounds.247, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.247, ptr %a.bounds.234, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.248, ptr %a.data.233, i64 %t245, i1 false)
  %fat.data.249 = insertvalue {ptr, ptr} undef, ptr %a.data.248, 0
  %fat.250 = insertvalue {ptr, ptr} %fat.data.249, ptr %a.bounds.247, 1
  ret {ptr, ptr} %fat.250
}


; ============================================================
; FUNCTION &
  ; [sparrow-metrics.adb:83:4]
; ============================================================
define {ptr, ptr} @sparrow__metrics___26_s4100564902({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %left_s12105 = alloca {ptr, ptr}
  %right_s12106 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %left_s12105
  store {ptr, ptr} %p1, ptr %right_s12106
  ; [sparrow-metrics.adb:84:7]
  ; RETURN from &
  ; [sparrow-metrics.adb:84:7]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t6 = load {ptr, ptr}, ptr %left_s12105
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
  %t19 = icmp eq i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L123, label %L124  ; IF expression condition
L123:
  %t23 = load {ptr, ptr}, ptr %right_s12106
  br label %L125
L125:
  br label %L122
L124:
  ; -- condition of arm #2
  %t25 = load {ptr, ptr}, ptr %right_s12106
  %a.bounds.26 = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %t31 = sext i32 %a1.first.28 to i64
  %t32 = sext i32 %a1.last.30 to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %t37 = add i32 0, 0
  %t39 = sext i32 %t37 to i64
  %t38 = icmp eq i64 %t36, %t39
  %t40 = zext i1 %t38 to i8
  %t41 = icmp ne i8 %t40, 0
  br i1 %t41, label %L126, label %L127  ; IF expression condition
L126:
  %t42 = load {ptr, ptr}, ptr %left_s12105
  br label %L128
L128:
  br label %L122
L127:
  ; apply Labels (type conversion)
  ; apply Str (type conversion)
  %t43 = load {ptr, ptr}, ptr %left_s12105
  %a.bounds.44 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 0
  %a1.first.46 = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  %t51 = icmp sle i32 %a1.first.46, %a1.last.48
  %t52 = icmp slt i32 %a1.first.46, 1
  %t53 = icmp sgt i32 %a1.first.46, 2147483647
  %t54 = or i1 %t52, %t53  ; low bound outside index subtype
  %t55 = icmp slt i32 %a1.last.48, 1
  %t56 = icmp sgt i32 %a1.last.48, 2147483647
  %t57 = or i1 %t55, %t56  ; high bound outside index subtype
  %t58 = or i1 %t54, %t57
  %t59 = and i1 %t51, %t58  ; non-null dim bound outside index subtype
  br i1 %t59, label %L129, label %L130, !prof !0
L129:
  br label %L131
L131:
  %t60 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t60)  ; array bound outside target index subtype
  unreachable
L130:
  %t61 = getelementptr [1 x i8], ptr @.str7, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t61, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd9, 1
  ; apply Str (type conversion)
  %t64 = load {ptr, ptr}, ptr %right_s12106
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
  br i1 %t80, label %L132, label %L133, !prof !0
L132:
  br label %L131  ; array bound outside target index subtype
L133:
  %a.bounds.81 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %a.data = extractvalue {ptr, ptr} %t43, 0
  %a.bounds.87 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %a.data.92 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.93 = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %a.data.98 = extractvalue {ptr, ptr} %t64, 0
  %t99 = sext i32 %a1.first.83 to i64
  %t100 = sext i32 %a1.last.85 to i64
  %t101 = sub i64 %t100, %t99
  %t102 = add i64 %t101, 1
  %t103 = icmp sgt i64 %t99, %t100
  %t104 = select i1 %t103, i64 0, i64 %t102
  %t105 = sext i32 %a1.first.89 to i64
  %t106 = sext i32 %a1.last.91 to i64
  %t107 = sub i64 %t106, %t105
  %t108 = add i64 %t107, 1
  %t109 = icmp sgt i64 %t105, %t106
  %t110 = select i1 %t109, i64 0, i64 %t108
  %t111 = add i64 %t104, %t110
  %t112 = sext i32 %a1.first.95 to i64
  %t113 = sext i32 %a1.last.97 to i64
  %t114 = sub i64 %t113, %t112
  %t115 = add i64 %t114, 1
  %t116 = icmp sgt i64 %t112, %t113
  %t117 = select i1 %t116, i64 0, i64 %t115
  %t118 = add i64 %t111, %t117
  %t119 = icmp eq i64 %t104, 0
  %t120 = select i1 %t119, i32 %a1.first.89, i32 %a1.first.83  ; result low (null-left → right's low)
  %t121 = icmp eq i64 %t111, 0
  %t122 = select i1 %t121, i32 %a1.first.95, i32 %t120  ; result low (null-left → right's low)
  %t123 = sext i32 %t122 to i64
  %t124 = add i64 %t123, %t118
  %t125 = sub i64 %t124, 1  ; low + total_len - 1
  %t126 = sext i32 %a1.last.97 to i64
  %t127 = select i1 %t121, i64 %t126, i64 %t125  ; result high (null-left → right's high)
  %t128 = icmp ne i64 %t118, 0
  %t130 = sext i32 2147483647 to i64
  %t131 = icmp sgt i64 %t127, %t130
  %t132 = and i1 %t131, %t128  ; upper-bound check (non-null result)
  br i1 %t132, label %L134, label %L135, !prof !0
L134:
  br label %L131  ; catenation result upper bound exceeds index subtype
L135:
  %a.block.bytes = add i64 %t118, 8  ; bounds and elements together
  %a.bounds.134 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.135 = getelementptr i8, ptr %a.bounds.134, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.135, ptr %a.data, i64 %t104, i1 false)
  %t136 = getelementptr i8, ptr %a.data.135, i64 %t104
  call void @llvm.memcpy.p0.p0.i64(ptr %t136, ptr %a.data.92, i64 %t110, i1 false)
  %t137 = add i64 %t104, %t110  ; past operand 2
  %t138 = getelementptr i8, ptr %a.data.135, i64 %t137
  call void @llvm.memcpy.p0.p0.i64(ptr %t138, ptr %a.data.98, i64 %t117, i1 false)
  %t139 = trunc i64 %t127 to i32
  %a1.first.addr.140 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  store i32 %t122, ptr %a1.first.addr.140
  %a1.last.addr.141 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  store i32 %t139, ptr %a1.last.addr.141
  %fat.data.142 = insertvalue {ptr, ptr} undef, ptr %a.data.135, 0
  %fat.143 = insertvalue {ptr, ptr} %fat.data.142, ptr %a.bounds.134, 1
  %a.bounds.144 = extractvalue {ptr, ptr} %fat.143, 1
  %a1.first.addr.145 = getelementptr inbounds i32, ptr %a.bounds.144, i32 0
  %a1.first.146 = load i32, ptr %a1.first.addr.145
  %a1.last.addr.147 = getelementptr inbounds i32, ptr %a.bounds.144, i32 1
  %a1.last.148 = load i32, ptr %a1.last.addr.147
  %t151 = icmp sle i32 %a1.first.146, %a1.last.148
  %t152 = icmp slt i32 %a1.first.146, 1
  %t153 = icmp sgt i32 %a1.first.146, 2147483647
  %t154 = or i1 %t152, %t153  ; low bound outside index subtype
  %t155 = icmp slt i32 %a1.last.148, 1
  %t156 = icmp sgt i32 %a1.last.148, 2147483647
  %t157 = or i1 %t155, %t156  ; high bound outside index subtype
  %t158 = or i1 %t154, %t157
  %t159 = and i1 %t151, %t158  ; non-null dim bound outside index subtype
  br i1 %t159, label %L136, label %L137, !prof !0
L136:
  br label %L131  ; array bound outside target index subtype
L137:
  br label %L138
L138:
  br label %L122
L122:
  %t160 = phi {ptr, ptr} [ %t23, %L125 ], [ %t42, %L128 ], [ %fat.143, %L138 ]
  %a.data.161 = extractvalue {ptr, ptr} %t160, 0
  %a.bounds.162 = extractvalue {ptr, ptr} %t160, 1
  %a1.first.addr.163 = getelementptr inbounds i32, ptr %a.bounds.162, i32 0
  %a1.first.164 = load i32, ptr %a1.first.addr.163
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %a.bounds.162, i32 1
  %a1.last.166 = load i32, ptr %a1.last.addr.165
  %t167 = sext i32 %a1.first.164 to i64
  %t168 = sext i32 %a1.last.166 to i64
  %t169 = sub i64 %t168, %t167
  %t170 = add i64 %t169, 1
  %t171 = icmp sgt i64 %t167, %t168
  %t172 = select i1 %t171, i64 0, i64 %t170
  %t173 = mul i64 %t172, 1
  %a.block.bytes.174 = add i64 %t173, 8  ; bounds and elements together
  %a.bounds.175 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.174)
  %a.data.176 = getelementptr i8, ptr %a.bounds.175, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.175, ptr %a.bounds.162, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.176, ptr %a.data.161, i64 %t173, i1 false)
  %fat.data.177 = insertvalue {ptr, ptr} undef, ptr %a.data.176, 0
  %fat.178 = insertvalue {ptr, ptr} %fat.data.177, ptr %a.bounds.175, 1
  ret {ptr, ptr} %fat.178
}


; ============================================================
; FUNCTION Same
  ; [sparrow-metrics.adb:91:4]
; ============================================================
define i8 @sparrow__metrics__same_s4074511686({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %left_s12108 = alloca {ptr, ptr}
  %right_s12109 = alloca {ptr, ptr}
  %t35 = alloca i8
  %offset_s12197 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %left_s12108
  store {ptr, ptr} %p1, ptr %right_s12109
  ; [sparrow-metrics.adb:93:7]
  ; RETURN from Same
  %t6 = load {ptr, ptr}, ptr %left_s12108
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
  %t19 = load {ptr, ptr}, ptr %right_s12109
  %a.bounds.20 = extractvalue {ptr, ptr} %t19, 1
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
  %t31 = icmp eq i64 %t17, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Landthen_check143
Landthen_check143:
  br i1 %t33, label %Landthen_right141, label %Landthen_done142
Landthen_right141:
  ; [sparrow-metrics.adb:93:17]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t35
  ; [sparrow-metrics.adb:93:17]
  ; FOR Offset IN  ... LOOP
  ; -- storage for loop parameter Offset
  ; -- compute range bounds
  %t36 = add i32 0, 0
  %t38 = load {ptr, ptr}, ptr %left_s12108
  %a.bounds.39 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.39, i32 0
  %a1.first.41 = load i32, ptr %a1.first.addr.40
  %a1.last.addr.42 = getelementptr inbounds i32, ptr %a.bounds.39, i32 1
  %a1.last.43 = load i32, ptr %a1.last.addr.42
  %t44 = sext i32 %a1.first.41 to i64
  %t45 = sext i32 %a1.last.43 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = add i32 0, 1
  %t52 = sext i32 %t50 to i64
  %t53 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t49, i64 %t52)
  %t54 = extractvalue {i64, i1} %t53, 0
  %t55 = extractvalue {i64, i1} %t53, 1
  br i1 %t55, label %L146, label %L147, !prof !0
L146:
  br label %L148
L148:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t56)  ; arithmetic overflow
  unreachable
L147:
  %t59 = sext i32 -2147483648 to i64
  %t60 = sext i32 2147483647 to i64
  %t61 = icmp sge i64 %t54, %t59
  %t62 = icmp sle i64 %t54, %t60
  %t63 = and i1 %t61, %t62
  br i1 %t63, label %L150, label %L149, !prof !1
L149:
  br label %L148  ; bound check
L150:
  %t64 = trunc i64 %t54 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Offset.range.null = icmp sgt i32 %t36, %t64
  br i1 %Offset.range.null, label %L154, label %L151, !prof !5  ; -> loop.exit / loop.init
L151:
  store i32 %t36, ptr %offset_s12197
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L152
L152:
  %t67 = load i32, ptr %offset_s12197
  ; -- the predicate, for this value of the loop parameter
  ; apply Left (symbol)
  %t68 = load {ptr, ptr}, ptr %left_s12108
  %a.data = extractvalue {ptr, ptr} %t68, 0
  %a.bounds.70 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %t76 = load {ptr, ptr}, ptr %left_s12108
  %a.bounds.77 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %t80 = load i32, ptr %offset_s12197
  %t82 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.79, i32 %t80)
  %t83 = extractvalue {i32, i1} %t82, 0
  %t84 = extractvalue {i32, i1} %t82, 1
  br i1 %t84, label %L155, label %L156, !prof !0
L155:
  br label %L148  ; arithmetic overflow
L156:
  %a.last = sext i32 %t83 to i64
  %t86 = sext i32 %a1.first.72 to i64
  %t87 = sext i32 %a1.last.74 to i64
  %index.offset = sub i64 %a.last, %t86  ; index - first
  %t89 = sub i64 %t87, %t86
  %t90 = add i64 %t89, 1
  %t91 = icmp slt i64 %t90, 1
  %index.room = select i1 %t91, i64 0, i64 %t90  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L157, label %L158, !prof !0
L157:
  br label %L148  ; index check failed
L158:
  %t94 = sext i32 %t83 to i64
  %t95 = sext i32 %a1.first.72 to i64
  %elt.offset = sub nsw i64 %t94, %t95  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds double, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load double, ptr %a.elt.addr  ; A (I)
  ; apply Right (symbol)
  %t99 = load {ptr, ptr}, ptr %right_s12109
  %a.data.100 = extractvalue {ptr, ptr} %t99, 0
  %a.bounds.101 = extractvalue {ptr, ptr} %t99, 1
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.101, i32 0
  %a1.first.103 = load i32, ptr %a1.first.addr.102
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.101, i32 1
  %a1.last.105 = load i32, ptr %a1.last.addr.104
  %t107 = load {ptr, ptr}, ptr %right_s12109
  %a.bounds.108 = extractvalue {ptr, ptr} %t107, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %t111 = load i32, ptr %offset_s12197
  %t113 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.110, i32 %t111)
  %t114 = extractvalue {i32, i1} %t113, 0
  %t115 = extractvalue {i32, i1} %t113, 1
  br i1 %t115, label %L159, label %L160, !prof !0
L159:
  br label %L148  ; arithmetic overflow
L160:
  %a.last.116 = sext i32 %t114 to i64
  %t117 = sext i32 %a1.first.103 to i64
  %t118 = sext i32 %a1.last.105 to i64
  %index.offset.119 = sub i64 %a.last.116, %t117  ; index - first
  %t120 = sub i64 %t118, %t117
  %t121 = add i64 %t120, 1
  %t122 = icmp slt i64 %t121, 1
  %index.room.123 = select i1 %t122, i64 0, i64 %t121  ; the elements
  %index.outside.124 = icmp uge i64 %index.offset.119, %index.room.123
  br i1 %index.outside.124, label %L161, label %L162, !prof !0
L161:
  br label %L148  ; index check failed
L162:
  %t125 = sext i32 %t114 to i64
  %t126 = sext i32 %a1.first.103 to i64
  %elt.offset.127 = sub nsw i64 %t125, %t126  ; index - A'FIRST
  %a.elt.addr.128 = getelementptr inbounds double, ptr %a.data.100, i64 %elt.offset.127  ; &A (I)
  %a.elt.129 = load double, ptr %a.elt.addr.128  ; A (I)
  %t130 = fcmp oeq double %a.elt, %a.elt.129
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br i1 %t132, label %L163, label %L164  ; the predicate decides / the domain goes on
L164:
  br label %L145
L163:
  br label %L153
L153:
  %Offset.at.last = icmp eq i32 %t67, %t64
  br i1 %Offset.at.last, label %L154, label %L165  ; -> loop.exit / loop.inc
L165:
  %t134 = add nsw i32 %t67, 1
  store i32 %t134, ptr %offset_s12197
  br label %L152
L154:
  br label %L144
  ; -- the predicate decided the value before the domain ran out
L145:
  store i8 0, ptr %t35
  br label %L144
L144:
  %t135 = load i8, ptr %t35
  %t136 = icmp ne i8 %t135, 0
  br label %Landthen_merge166
Landthen_merge166:
  br label %Landthen_done142
Landthen_done142:
  %t137 = phi i1 [ false, %Landthen_check143 ], [ %t136, %Landthen_merge166 ]
  %t138 = zext i1 %t137 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t138
}

; Protected object: Registry
@sparrow__metrics__registry = global [56 x i8] zeroinitializer, align 8  ; protected object

; Protected body: Registry

; ============================================================
; PROCEDURE Find_Or_Add
  ; [sparrow-metrics.adb:109:7]
; ============================================================
define void @sparrow__metrics__registry__find_or_add_s2308362402(ptr %__po, {ptr, ptr} %p0, {ptr, ptr} %p1, i8 %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, ptr nonnull noalias nocapture dereferenceable(4) %p5, ptr nonnull noalias nocapture dereferenceable(4) %p6) {
entry:
  %name_s12114 = alloca {ptr, ptr}
  %help_s12115 = alloca {ptr, ptr}
  %kind_s12116 = alloca i8
  %bounds_s12117 = alloca {ptr, ptr}
  %set_s12118 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %found_s12121 = alloca i32
  %width_s12122 = alloca i32
  %index_s12123 = alloca i32  ; loop parameter
  %t84 = alloca i1  ; whether the elements agree
  %t192 = alloca [49 x i8]  ; record aggregate
  %index_s12124 = alloca i32  ; loop parameter
  %t529 = alloca i1  ; whether the elements agree
  %t680 = alloca [24 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L168, label %L167, !prof !1  ; stack extent probe
L167:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L168
L168:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  store {ptr, ptr} %p0, ptr %name_s12114
  store {ptr, ptr} %p1, ptr %help_s12115
  store i8 %p2, ptr %kind_s12116
  store {ptr, ptr} %p3, ptr %bounds_s12117
  store {ptr, ptr} %p4, ptr %set_s12118
  %first_s12119 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  %of_name_s12120 = getelementptr i8, ptr %p6, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-metrics.adb:118:10]
  ; VAR Found : i32
  %t8 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t8, ptr %found_s12121
  ; [sparrow-metrics.adb:119:10]
  ; CONST Width : i32
  ; [sparrow-metrics.adb:119:40]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t9 = load i8, ptr %kind_s12116, !range !10
  %t11 = icmp eq i8 %t9, 2
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L170, label %L171  ; IF expression condition
L170:
  %t15 = load {ptr, ptr}, ptr %bounds_s12117
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = sext i32 %a1.first to i64
  %t22 = sext i32 %a1.last to i64
  %t23 = sub i64 %t22, %t21
  %t24 = add i64 %t23, 1
  %t25 = icmp sgt i64 %t21, %t22
  %t26 = select i1 %t25, i64 0, i64 %t24
  %t27 = add i32 0, 2
  %t29 = sext i32 %t27 to i64
  %t30 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t26, i64 %t29)
  %t31 = extractvalue {i64, i1} %t30, 0
  %t32 = extractvalue {i64, i1} %t30, 1
  br i1 %t32, label %L172, label %L173, !prof !0
L172:
  br label %L174
L174:
  %t33 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t33)  ; arithmetic overflow
  unreachable
L173:
  %t34 = trunc i64 %t31 to i32
  br label %L175
L175:
  br label %L169
L171:
  %t35 = add i32 0, 1
  br label %L176
L176:
  br label %L169
L169:
  %t36 = phi i32 [ %t34, %L175 ], [ %t35, %L176 ]
  store i32 %t36, ptr %width_s12122
  ; [sparrow-metrics.adb:121:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t37 = add i32 0, 1
  %t38 = load atomic volatile i32, ptr @sparrow__metrics__family_total seq_cst, align 4
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t37, %t38
  br i1 %Index.range.null, label %L180, label %L177, !prof !5  ; -> loop.exit / loop.init
L177:
  store i32 %t37, ptr %index_s12123
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L178
L178:
  %t41 = load i32, ptr %index_s12123
  ; [sparrow-metrics.adb:122:13]
  ; IF statement
  ; -- evaluate condition
  %t43 = load i32, ptr %index_s12123, !range !9
  %index.below.first = icmp slt i32 %t43, 1
  %index.above.last = icmp sgt i32 %t43, 256
  %t46 = or i1 %index.below.first, %index.above.last
  br i1 %t46, label %L182, label %L183, !prof !0
L182:
  br label %L174  ; index check failed
L183:
  %t47 = zext i32 %t43 to i64
  %elt.offset = sub nsw i64 %t47, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [49 x i8], ptr @sparrow__metrics__families, i64 %elt.offset  ; &A (I) (composite component)
  %t50 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t51 = load {ptr, ptr}, ptr %t50  ; .Name
  %a.data = extractvalue {ptr, ptr} %t51, 0
  %t54 = icmp eq ptr %a.data, null
  br i1 %t54, label %L184, label %L185, !prof !0
L184:
  br label %L174  ; access check (null dereference)
L185:
  %t55 = load {ptr, ptr}, ptr %name_s12114
  %a.bounds.56 = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t61 = sext i32 %a1.first.58 to i64
  %t62 = sext i32 %a1.last.60 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %a.bounds.67 = extractvalue {ptr, ptr} %t55, 1
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.67, i32 0
  %a1.first.69 = load i32, ptr %a1.first.addr.68
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.67, i32 1
  %a1.last.71 = load i32, ptr %a1.last.addr.70
  %t72 = sext i32 %a1.first.69 to i64
  %t73 = sext i32 %a1.last.71 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %t78 = icmp eq i64 %t66, %t77
  %a.data.79 = extractvalue {ptr, ptr} %t51, 0
  %a.data.80 = extractvalue {ptr, ptr} %t55, 0
  %t81 = icmp eq i64 %t66, 0
  %t82 = icmp eq i64 %t77, 0
  %t83 = and i1 %t81, %t82
  store i1 %t78, ptr %t84
  br i1 %t78, label %L186, label %L187
L186:
  %t85 = call i32 @memcmp (ptr %a.data.79, ptr %a.data.80, i64 %t66)
  %t86 = icmp eq i32 %t85, 0
  store i1 %t86, ptr %t84
  br label %L187
L187:
  %t87 = load i1, ptr %t84
  %t88 = or i1 %t83, %t87
  %t89 = zext i1 %t88 to i8
  %t90 = icmp ne i8 %t89, 0
  br i1 %t90, label %L188, label %L189  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L188:
  ; [sparrow-metrics.adb:123:16]
  ; ASSIGN Found :=
  %t91 = load i32, ptr %index_s12123, !range !9
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t91, ptr %found_s12121  ; assignment
  ; [sparrow-metrics.adb:124:16]
  ; EXIT (innermost loop)
  br label %L180  ; unconditional exit
L189:
  br label %L181
  ; -- END IF
L181:
  br label %L179
L179:
  %Index.at.last = icmp eq i32 %t41, %t38
  br i1 %Index.at.last, label %L180, label %L190  ; -> loop.exit / loop.inc
L190:
  %t94 = add nsw i32 %t41, 1
  store i32 %t94, ptr %index_s12123
  br label %L178
L180:
  ; [sparrow-metrics.adb:128:10]
  ; IF statement
  ; -- evaluate condition
  %t95 = load i32, ptr %found_s12121, !range !9
  %t96 = add i32 0, 0
  %t97 = icmp eq i32 %t95, %t96
  %t98 = zext i1 %t97 to i8
  %t99 = icmp ne i8 %t98, 0
  br i1 %t99, label %L192, label %L193  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L192:
  ; [sparrow-metrics.adb:129:13]
  ; IF statement
  ; -- evaluate condition
  %t100 = load atomic volatile i32, ptr @sparrow__metrics__family_total seq_cst, align 4
  %t102 = icmp eq i32 %t100, 256
  %t103 = zext i1 %t102 to i8
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L195, label %L196  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L195:
  ; [sparrow-metrics.adb:130:16]
  ; RAISE sparrow__metrics__invalid_metric
  %t105 = getelementptr [9 x i8], ptr @.str8, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t105, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd10, 1
  %t110 = sext i32 256 to i64
  %t111 = call {ptr, ptr} @__ada_integer_image(i64 %t110)  ; 'IMAGE
  %t112 = getelementptr [13 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.113 = insertvalue {ptr, ptr} undef, ptr %t112, 0
  %fat.114 = insertvalue {ptr, ptr} %fat.data.113, ptr @.bnd11, 1
  %a.bounds.115 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %a1.last.addr.118 = getelementptr inbounds i32, ptr %a.bounds.115, i32 1
  %a1.last.119 = load i32, ptr %a1.last.addr.118
  %a.data.120 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.121 = extractvalue {ptr, ptr} %t111, 1
  %a1.first.addr.122 = getelementptr inbounds i32, ptr %a.bounds.121, i32 0
  %a1.first.123 = load i32, ptr %a1.first.addr.122
  %a1.last.addr.124 = getelementptr inbounds i32, ptr %a.bounds.121, i32 1
  %a1.last.125 = load i32, ptr %a1.last.addr.124
  %a.data.126 = extractvalue {ptr, ptr} %t111, 0
  %a.bounds.127 = extractvalue {ptr, ptr} %fat.114, 1
  %a1.first.addr.128 = getelementptr inbounds i32, ptr %a.bounds.127, i32 0
  %a1.first.129 = load i32, ptr %a1.first.addr.128
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.127, i32 1
  %a1.last.131 = load i32, ptr %a1.last.addr.130
  %a.data.132 = extractvalue {ptr, ptr} %fat.114, 0
  %t133 = sext i32 %a1.first.117 to i64
  %t134 = sext i32 %a1.last.119 to i64
  %t135 = sub i64 %t134, %t133
  %t136 = add i64 %t135, 1
  %t137 = icmp sgt i64 %t133, %t134
  %t138 = select i1 %t137, i64 0, i64 %t136
  %t139 = sext i32 %a1.first.123 to i64
  %t140 = sext i32 %a1.last.125 to i64
  %t141 = sub i64 %t140, %t139
  %t142 = add i64 %t141, 1
  %t143 = icmp sgt i64 %t139, %t140
  %t144 = select i1 %t143, i64 0, i64 %t142
  %t145 = add i64 %t138, %t144
  %t146 = sext i32 %a1.first.129 to i64
  %t147 = sext i32 %a1.last.131 to i64
  %t148 = sub i64 %t147, %t146
  %t149 = add i64 %t148, 1
  %t150 = icmp sgt i64 %t146, %t147
  %t151 = select i1 %t150, i64 0, i64 %t149
  %t152 = add i64 %t145, %t151
  %t153 = icmp eq i64 %t138, 0
  %t154 = select i1 %t153, i32 %a1.first.123, i32 %a1.first.117  ; result low (null-left → right's low)
  %t155 = icmp eq i64 %t145, 0
  %t156 = select i1 %t155, i32 %a1.first.129, i32 %t154  ; result low (null-left → right's low)
  %t157 = sext i32 %t156 to i64
  %t158 = add i64 %t157, %t152
  %t159 = sub i64 %t158, 1  ; low + total_len - 1
  %t160 = sext i32 %a1.last.131 to i64
  %t161 = select i1 %t155, i64 %t160, i64 %t159  ; result high (null-left → right's high)
  %t162 = icmp ne i64 %t152, 0
  %t164 = sext i32 2147483647 to i64
  %t165 = icmp sgt i64 %t161, %t164
  %t166 = and i1 %t165, %t162  ; upper-bound check (non-null result)
  br i1 %t166, label %L197, label %L198, !prof !0
L197:
  br label %L174  ; catenation result upper bound exceeds index subtype
L198:
  %a.block.bytes = add i64 %t152, 8  ; bounds and elements together
  %a.bounds.168 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.169 = getelementptr i8, ptr %a.bounds.168, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.169, ptr %a.data.120, i64 %t138, i1 false)
  %t170 = getelementptr i8, ptr %a.data.169, i64 %t138
  call void @llvm.memcpy.p0.p0.i64(ptr %t170, ptr %a.data.126, i64 %t144, i1 false)
  %t171 = add i64 %t138, %t144  ; past operand 2
  %t172 = getelementptr i8, ptr %a.data.169, i64 %t171
  call void @llvm.memcpy.p0.p0.i64(ptr %t172, ptr %a.data.132, i64 %t151, i1 false)
  %t173 = trunc i64 %t161 to i32
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  store i32 %t156, ptr %a1.first.addr.174
  %a1.last.addr.175 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  store i32 %t173, ptr %a1.last.addr.175
  %fat.data.176 = insertvalue {ptr, ptr} undef, ptr %a.data.169, 0
  %fat.177 = insertvalue {ptr, ptr} %fat.data.176, ptr %a.bounds.168, 1
  call void @__ada_pend_message({ptr, ptr} %fat.177)
  %t178 = ptrtoint ptr @__exc.sparrow__metrics__invalid_metric to i64
  call void @__ada_raise(i64 %t178)  ; raise statement
  unreachable
L196:
  br label %L194
  ; -- END IF
L194:
  ; [sparrow-metrics.adb:132:13]
  ; ASSIGN indexed/slice :=
  %t180 = load atomic volatile i32, ptr @sparrow__metrics__family_total seq_cst, align 4
  %t181 = add i32 0, 1
  %t183 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t180, i32 %t181)
  %t184 = extractvalue {i32, i1} %t183, 0
  %t185 = extractvalue {i32, i1} %t183, 1
  br i1 %t185, label %L199, label %L200, !prof !0
L199:
  br label %L174  ; arithmetic overflow
L200:
  %index.below.first.186 = icmp slt i32 %t184, 1
  %index.above.last.187 = icmp sgt i32 %t184, 256
  %t188 = or i1 %index.below.first.186, %index.above.last.187
  br i1 %t188, label %L201, label %L202, !prof !0
L201:
  br label %L174  ; index check failed
L202:
  %t189 = zext i32 %t184 to i64
  %elt.offset.190 = sub nsw i64 %t189, 1  ; index - A'FIRST
  %a.elt.addr.191 = getelementptr inbounds [49 x i8], ptr @sparrow__metrics__families, i64 %elt.offset.190  ; &A (I) (composite component)
  %t193 = getelementptr i8, ptr %t192, i64 0  ; field
  %t194 = load {ptr, ptr}, ptr %name_s12114
  %a.bounds.195 = extractvalue {ptr, ptr} %t194, 1
  %a1.first.addr.196 = getelementptr inbounds i32, ptr %a.bounds.195, i32 0
  %a1.first.197 = load i32, ptr %a1.first.addr.196
  %a1.last.addr.198 = getelementptr inbounds i32, ptr %a.bounds.195, i32 1
  %a1.last.199 = load i32, ptr %a1.last.addr.198
  %t200 = icmp sgt i32 %a1.first.197, %a1.last.199
  br i1 %t200, label %L203, label %L204
L204:
  %t203 = icmp sge i32 %a1.first.197, 1
  %t204 = icmp sle i32 %a1.first.197, 2147483647
  %t205 = and i1 %t203, %t204
  br i1 %t205, label %L206, label %L205, !prof !1
L205:
  br label %L174  ; bound check
L206:
  %t208 = icmp sge i32 %a1.last.199, 1
  %t209 = icmp sle i32 %a1.last.199, 2147483647
  %t210 = and i1 %t208, %t209
  br i1 %t210, label %L208, label %L207, !prof !1
L207:
  br label %L174  ; bound check
L208:
  br label %L203
L203:
  %t211 = sext i32 %a1.first.197 to i64
  %t212 = sext i32 %a1.last.199 to i64
  %t213 = sub i64 %t212, %t211
  %t214 = add i64 %t213, 1
  %t215 = icmp sgt i64 %t211, %t212
  %t216 = select i1 %t215, i64 0, i64 %t214
  %a.data.217 = extractvalue {ptr, ptr} %t194, 0
  %t218 = add i64 %t216, 8  ; the bounds lead the elements
  %t219 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t218)  ; collection pool
  %t220 = getelementptr i8, ptr %t219, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t220, ptr %a.data.217, i64 %t216, i1 false)
  %a1.first.addr.221 = getelementptr inbounds i32, ptr %t219, i32 0
  store i32 %a1.first.197, ptr %a1.first.addr.221
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %t219, i32 1
  store i32 %a1.last.199, ptr %a1.last.addr.222
  %fat.data.223 = insertvalue {ptr, ptr} undef, ptr %t220, 0
  %fat.224 = insertvalue {ptr, ptr} %fat.data.223, ptr %t219, 1
  store {ptr, ptr} %fat.224, ptr %t193
  %t225 = getelementptr i8, ptr %t192, i64 16  ; field
  %t226 = load {ptr, ptr}, ptr %help_s12115
  %a.bounds.227 = extractvalue {ptr, ptr} %t226, 1
  %a1.first.addr.228 = getelementptr inbounds i32, ptr %a.bounds.227, i32 0
  %a1.first.229 = load i32, ptr %a1.first.addr.228
  %a1.last.addr.230 = getelementptr inbounds i32, ptr %a.bounds.227, i32 1
  %a1.last.231 = load i32, ptr %a1.last.addr.230
  %t232 = icmp sgt i32 %a1.first.229, %a1.last.231
  br i1 %t232, label %L209, label %L210
L210:
  %t235 = icmp sge i32 %a1.first.229, 1
  %t236 = icmp sle i32 %a1.first.229, 2147483647
  %t237 = and i1 %t235, %t236
  br i1 %t237, label %L212, label %L211, !prof !1
L211:
  br label %L174  ; bound check
L212:
  %t240 = icmp sge i32 %a1.last.231, 1
  %t241 = icmp sle i32 %a1.last.231, 2147483647
  %t242 = and i1 %t240, %t241
  br i1 %t242, label %L214, label %L213, !prof !1
L213:
  br label %L174  ; bound check
L214:
  br label %L209
L209:
  %t243 = sext i32 %a1.first.229 to i64
  %t244 = sext i32 %a1.last.231 to i64
  %t245 = sub i64 %t244, %t243
  %t246 = add i64 %t245, 1
  %t247 = icmp sgt i64 %t243, %t244
  %t248 = select i1 %t247, i64 0, i64 %t246
  %a.data.249 = extractvalue {ptr, ptr} %t226, 0
  %t250 = add i64 %t248, 8  ; the bounds lead the elements
  %t251 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t250)  ; collection pool
  %t252 = getelementptr i8, ptr %t251, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t252, ptr %a.data.249, i64 %t248, i1 false)
  %a1.first.addr.253 = getelementptr inbounds i32, ptr %t251, i32 0
  store i32 %a1.first.229, ptr %a1.first.addr.253
  %a1.last.addr.254 = getelementptr inbounds i32, ptr %t251, i32 1
  store i32 %a1.last.231, ptr %a1.last.addr.254
  %fat.data.255 = insertvalue {ptr, ptr} undef, ptr %t252, 0
  %fat.256 = insertvalue {ptr, ptr} %fat.data.255, ptr %t251, 1
  store {ptr, ptr} %fat.256, ptr %t225
  %t257 = getelementptr i8, ptr %t192, i64 32  ; field
  %t258 = load i8, ptr %kind_s12116, !range !10
  store i8 %t258, ptr %t257
  %t259 = getelementptr i8, ptr %t192, i64 33  ; field
  ; [sparrow-metrics.adb:136:27]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t260 = load i8, ptr %kind_s12116, !range !10
  %t262 = icmp eq i8 %t260, 2
  %t263 = zext i1 %t262 to i8
  %t264 = icmp ne i8 %t263, 0
  br i1 %t264, label %L216, label %L217  ; IF expression condition
L216:
  %t265 = load {ptr, ptr}, ptr %bounds_s12117
  %a.bounds.266 = extractvalue {ptr, ptr} %t265, 1
  %a1.first.addr.267 = getelementptr inbounds i32, ptr %a.bounds.266, i32 0
  %a1.first.268 = load i32, ptr %a1.first.addr.267
  %a1.last.addr.269 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  %a1.last.270 = load i32, ptr %a1.last.addr.269
  %t271 = icmp sgt i32 %a1.first.268, %a1.last.270
  br i1 %t271, label %L218, label %L219
L219:
  %t274 = icmp sge i32 %a1.first.268, 1
  %t275 = icmp sle i32 %a1.first.268, 2147483647
  %t276 = and i1 %t274, %t275
  br i1 %t276, label %L221, label %L220, !prof !1
L220:
  br label %L174  ; bound check
L221:
  %t279 = icmp sge i32 %a1.last.270, 1
  %t280 = icmp sle i32 %a1.last.270, 2147483647
  %t281 = and i1 %t279, %t280
  br i1 %t281, label %L223, label %L222, !prof !1
L222:
  br label %L174  ; bound check
L223:
  br label %L218
L218:
  %t282 = sext i32 %a1.first.268 to i64
  %t283 = sext i32 %a1.last.270 to i64
  %t284 = sub i64 %t283, %t282
  %t285 = add i64 %t284, 1
  %t286 = icmp sgt i64 %t282, %t283
  %t287 = select i1 %t286, i64 0, i64 %t285
  %t288 = mul i64 %t287, 8  ; * element size
  %t289 = mul i64 %t287, 8  ; * element size
  %a.data.290 = extractvalue {ptr, ptr} %t265, 0
  %t291 = add i64 %t288, 8  ; the bounds lead the elements
  %t292 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__metrics__bounds_access, i64 %t291)  ; collection pool
  %t293 = getelementptr i8, ptr %t292, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t293, ptr %a.data.290, i64 %t289, i1 false)
  %a1.first.addr.294 = getelementptr inbounds i32, ptr %t292, i32 0
  store i32 %a1.first.268, ptr %a1.first.addr.294
  %a1.last.addr.295 = getelementptr inbounds i32, ptr %t292, i32 1
  store i32 %a1.last.270, ptr %a1.last.addr.295
  %fat.data.296 = insertvalue {ptr, ptr} undef, ptr %t293, 0
  %fat.297 = insertvalue {ptr, ptr} %fat.data.296, ptr %t292, 1
  br label %L224
L224:
  br label %L215
L217:
  %t298 = inttoptr i64 0 to ptr
  %t299 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  br label %L225
L225:
  br label %L215
L215:
  %t300 = phi {ptr, ptr} [ %fat.297, %L224 ], [ %t299, %L225 ]
  store {ptr, ptr} %t300, ptr %t259
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.191, ptr %t192, i64 49, i1 false)
  ; [sparrow-metrics.adb:137:13]
  ; ASSIGN Family_Total :=
  %t302 = load atomic volatile i32, ptr @sparrow__metrics__family_total seq_cst, align 4
  %t303 = add i32 0, 1
  %t305 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t302, i32 %t303)
  %t306 = extractvalue {i32, i1} %t305, 0
  %t307 = extractvalue {i32, i1} %t305, 1
  br i1 %t307, label %L226, label %L227, !prof !0
L226:
  br label %L174  ; arithmetic overflow
L227:
  %t311 = icmp sge i32 %t306, 0
  %t312 = icmp sle i32 %t306, 2147483647
  %t313 = and i1 %t311, %t312
  br i1 %t313, label %L229, label %L228, !prof !1
L228:
  br label %L174  ; bound check
L229:
  store atomic volatile i32 %t306, ptr @sparrow__metrics__family_total seq_cst, align 4  ; assignment
  ; [sparrow-metrics.adb:138:13]
  ; ASSIGN Found :=
  %t314 = load atomic volatile i32, ptr @sparrow__metrics__family_total seq_cst, align 4
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t314, ptr %found_s12121  ; assignment
  br label %L191

  ; -- ELSIF #1
  ; [sparrow-metrics.adb:139:10]
L193:
  %t317 = load i32, ptr %found_s12121, !range !9
  %index.below.first.318 = icmp slt i32 %t317, 1
  %index.above.last.319 = icmp sgt i32 %t317, 256
  %t320 = or i1 %index.below.first.318, %index.above.last.319
  br i1 %t320, label %L230, label %L231, !prof !0
L230:
  br label %L174  ; index check failed
L231:
  %t321 = zext i32 %t317 to i64
  %elt.offset.322 = sub nsw i64 %t321, 1  ; index - A'FIRST
  %a.elt.addr.323 = getelementptr inbounds [49 x i8], ptr @sparrow__metrics__families, i64 %elt.offset.322  ; &A (I) (composite component)
  %t324 = getelementptr i8, ptr %a.elt.addr.323, i64 32  ; field
  %t325 = load i8, ptr %t324  ; .Kind
  %t326 = load i8, ptr %kind_s12116, !range !10
  %t327 = icmp ne i8 %t325, %t326
  %t328 = zext i1 %t327 to i8
  %t329 = icmp ne i8 %t328, 0
  br i1 %t329, label %L232, label %L233  ; ELSIF cond
L232:
  ; [sparrow-metrics.adb:140:13]
  ; RAISE sparrow__metrics__invalid_metric
  ; apply To_String (function)
  %t330 = load {ptr, ptr}, ptr %name_s12114
  %t331 = getelementptr [46 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.332 = insertvalue {ptr, ptr} undef, ptr %t331, 0
  %fat.333 = insertvalue {ptr, ptr} %fat.data.332, ptr @.bnd12, 1
  %a.bounds.334 = extractvalue {ptr, ptr} %t330, 1
  %a1.first.addr.335 = getelementptr inbounds i32, ptr %a.bounds.334, i32 0
  %a1.first.336 = load i32, ptr %a1.first.addr.335
  %a1.last.addr.337 = getelementptr inbounds i32, ptr %a.bounds.334, i32 1
  %a1.last.338 = load i32, ptr %a1.last.addr.337
  %a.data.339 = extractvalue {ptr, ptr} %t330, 0
  %a.bounds.340 = extractvalue {ptr, ptr} %fat.333, 1
  %a1.first.addr.341 = getelementptr inbounds i32, ptr %a.bounds.340, i32 0
  %a1.first.342 = load i32, ptr %a1.first.addr.341
  %a1.last.addr.343 = getelementptr inbounds i32, ptr %a.bounds.340, i32 1
  %a1.last.344 = load i32, ptr %a1.last.addr.343
  %a.data.345 = extractvalue {ptr, ptr} %fat.333, 0
  %t346 = sext i32 %a1.first.336 to i64
  %t347 = sext i32 %a1.last.338 to i64
  %t348 = sub i64 %t347, %t346
  %t349 = add i64 %t348, 1
  %t350 = icmp sgt i64 %t346, %t347
  %t351 = select i1 %t350, i64 0, i64 %t349
  %t352 = sext i32 %a1.first.342 to i64
  %t353 = sext i32 %a1.last.344 to i64
  %t354 = sub i64 %t353, %t352
  %t355 = add i64 %t354, 1
  %t356 = icmp sgt i64 %t352, %t353
  %t357 = select i1 %t356, i64 0, i64 %t355
  %t358 = add i64 %t351, %t357
  %t359 = icmp eq i64 %t351, 0
  %t360 = select i1 %t359, i32 %a1.first.342, i32 %a1.first.336  ; result low (null-left → right's low)
  %t361 = sext i32 %t360 to i64
  %t362 = add i64 %t361, %t358
  %t363 = sub i64 %t362, 1  ; low + total_len - 1
  %t364 = sext i32 %a1.last.344 to i64
  %t365 = select i1 %t359, i64 %t364, i64 %t363  ; result high (null-left → right's high)
  %t366 = icmp ne i64 %t358, 0
  %t368 = sext i32 2147483647 to i64
  %t369 = icmp sgt i64 %t365, %t368
  %t370 = and i1 %t369, %t366  ; upper-bound check (non-null result)
  br i1 %t370, label %L234, label %L235, !prof !0
L234:
  br label %L174  ; catenation result upper bound exceeds index subtype
L235:
  %a.block.bytes.371 = add i64 %t358, 8  ; bounds and elements together
  %a.bounds.372 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.371)
  %a.data.373 = getelementptr i8, ptr %a.bounds.372, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.373, ptr %a.data.339, i64 %t351, i1 false)
  %t374 = getelementptr i8, ptr %a.data.373, i64 %t351
  call void @llvm.memcpy.p0.p0.i64(ptr %t374, ptr %a.data.345, i64 %t357, i1 false)
  %t375 = trunc i64 %t365 to i32
  %a1.first.addr.376 = getelementptr inbounds i32, ptr %a.bounds.372, i32 0
  store i32 %t360, ptr %a1.first.addr.376
  %a1.last.addr.377 = getelementptr inbounds i32, ptr %a.bounds.372, i32 1
  store i32 %t375, ptr %a1.last.addr.377
  %fat.data.378 = insertvalue {ptr, ptr} undef, ptr %a.data.373, 0
  %fat.379 = insertvalue {ptr, ptr} %fat.data.378, ptr %a.bounds.372, 1
  %t380 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.379)
  call void @__ada_pend_message({ptr, ptr} %t380)
  %t381 = ptrtoint ptr @__exc.sparrow__metrics__invalid_metric to i64
  call void @__ada_raise(i64 %t381)  ; raise statement
  unreachable

  ; -- ELSIF #2
  ; [sparrow-metrics.adb:141:10]
L233:
  %t382 = load i8, ptr %kind_s12116, !range !10
  %t384 = icmp eq i8 %t382, 2
  %t385 = zext i1 %t384 to i8
  %t386 = icmp ne i8 %t385, 0
  br label %Landthen_check238
Landthen_check238:
  br i1 %t386, label %Landthen_right236, label %Landthen_done237
Landthen_right236:
  ; apply Same (function)
  %t388 = load i32, ptr %found_s12121, !range !9
  %index.below.first.389 = icmp slt i32 %t388, 1
  %index.above.last.390 = icmp sgt i32 %t388, 256
  %t391 = or i1 %index.below.first.389, %index.above.last.390
  br i1 %t391, label %L239, label %L240, !prof !0
L239:
  br label %L174  ; index check failed
L240:
  %t392 = zext i32 %t388 to i64
  %elt.offset.393 = sub nsw i64 %t392, 1  ; index - A'FIRST
  %a.elt.addr.394 = getelementptr inbounds [49 x i8], ptr @sparrow__metrics__families, i64 %elt.offset.393  ; &A (I) (composite component)
  %t395 = getelementptr i8, ptr %a.elt.addr.394, i64 33  ; field
  %t396 = load {ptr, ptr}, ptr %t395  ; .Bounds
  %a.data.398 = extractvalue {ptr, ptr} %t396, 0
  %t399 = icmp eq ptr %a.data.398, null
  br i1 %t399, label %L241, label %L242, !prof !0
L241:
  br label %L174  ; access check (null dereference)
L242:
  %t400 = load {ptr, ptr}, ptr %bounds_s12117
  %t401 = call i8 @sparrow__metrics__same_s4074511686({ptr, ptr} %t396, {ptr, ptr} %t400)
  %t403 = icmp ne i8 %t401, 0
  %t404 = xor i1 %t403, 1
  %t402 = zext i1 %t404 to i8
  %t405 = icmp ne i8 %t402, 0
  br label %Landthen_merge243
Landthen_merge243:
  br label %Landthen_done237
Landthen_done237:
  %t406 = phi i1 [ false, %Landthen_check238 ], [ %t405, %Landthen_merge243 ]
  %t407 = zext i1 %t406 to i8
  %t408 = icmp ne i8 %t407, 0
  br i1 %t408, label %L244, label %L245  ; ELSIF cond
L244:
  ; [sparrow-metrics.adb:142:13]
  ; RAISE sparrow__metrics__invalid_metric
  ; apply To_String (function)
  %t409 = load {ptr, ptr}, ptr %name_s12114
  %t410 = getelementptr [38 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.411 = insertvalue {ptr, ptr} undef, ptr %t410, 0
  %fat.412 = insertvalue {ptr, ptr} %fat.data.411, ptr @.bnd13, 1
  %a.bounds.413 = extractvalue {ptr, ptr} %t409, 1
  %a1.first.addr.414 = getelementptr inbounds i32, ptr %a.bounds.413, i32 0
  %a1.first.415 = load i32, ptr %a1.first.addr.414
  %a1.last.addr.416 = getelementptr inbounds i32, ptr %a.bounds.413, i32 1
  %a1.last.417 = load i32, ptr %a1.last.addr.416
  %a.data.418 = extractvalue {ptr, ptr} %t409, 0
  %a.bounds.419 = extractvalue {ptr, ptr} %fat.412, 1
  %a1.first.addr.420 = getelementptr inbounds i32, ptr %a.bounds.419, i32 0
  %a1.first.421 = load i32, ptr %a1.first.addr.420
  %a1.last.addr.422 = getelementptr inbounds i32, ptr %a.bounds.419, i32 1
  %a1.last.423 = load i32, ptr %a1.last.addr.422
  %a.data.424 = extractvalue {ptr, ptr} %fat.412, 0
  %t425 = sext i32 %a1.first.415 to i64
  %t426 = sext i32 %a1.last.417 to i64
  %t427 = sub i64 %t426, %t425
  %t428 = add i64 %t427, 1
  %t429 = icmp sgt i64 %t425, %t426
  %t430 = select i1 %t429, i64 0, i64 %t428
  %t431 = sext i32 %a1.first.421 to i64
  %t432 = sext i32 %a1.last.423 to i64
  %t433 = sub i64 %t432, %t431
  %t434 = add i64 %t433, 1
  %t435 = icmp sgt i64 %t431, %t432
  %t436 = select i1 %t435, i64 0, i64 %t434
  %t437 = add i64 %t430, %t436
  %t438 = icmp eq i64 %t430, 0
  %t439 = select i1 %t438, i32 %a1.first.421, i32 %a1.first.415  ; result low (null-left → right's low)
  %t440 = sext i32 %t439 to i64
  %t441 = add i64 %t440, %t437
  %t442 = sub i64 %t441, 1  ; low + total_len - 1
  %t443 = sext i32 %a1.last.423 to i64
  %t444 = select i1 %t438, i64 %t443, i64 %t442  ; result high (null-left → right's high)
  %t445 = icmp ne i64 %t437, 0
  %t447 = sext i32 2147483647 to i64
  %t448 = icmp sgt i64 %t444, %t447
  %t449 = and i1 %t448, %t445  ; upper-bound check (non-null result)
  br i1 %t449, label %L246, label %L247, !prof !0
L246:
  br label %L174  ; catenation result upper bound exceeds index subtype
L247:
  %a.block.bytes.450 = add i64 %t437, 8  ; bounds and elements together
  %a.bounds.451 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.450)
  %a.data.452 = getelementptr i8, ptr %a.bounds.451, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.452, ptr %a.data.418, i64 %t430, i1 false)
  %t453 = getelementptr i8, ptr %a.data.452, i64 %t430
  call void @llvm.memcpy.p0.p0.i64(ptr %t453, ptr %a.data.424, i64 %t436, i1 false)
  %t454 = trunc i64 %t444 to i32
  %a1.first.addr.455 = getelementptr inbounds i32, ptr %a.bounds.451, i32 0
  store i32 %t439, ptr %a1.first.addr.455
  %a1.last.addr.456 = getelementptr inbounds i32, ptr %a.bounds.451, i32 1
  store i32 %t454, ptr %a1.last.addr.456
  %fat.data.457 = insertvalue {ptr, ptr} undef, ptr %a.data.452, 0
  %fat.458 = insertvalue {ptr, ptr} %fat.data.457, ptr %a.bounds.451, 1
  %t459 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.458)
  call void @__ada_pend_message({ptr, ptr} %t459)
  %t460 = ptrtoint ptr @__exc.sparrow__metrics__invalid_metric to i64
  call void @__ada_raise(i64 %t460)  ; raise statement
  unreachable
L245:
  br label %L191
  ; -- END IF
L191:
  ; [sparrow-metrics.adb:144:10]
  ; ASSIGN Of_Name :=
  %t461 = load i32, ptr %found_s12121, !range !9
  %t465 = icmp sge i32 %t461, 1
  %t466 = icmp sle i32 %t461, 2147483647
  %t467 = and i1 %t465, %t466
  br i1 %t467, label %L249, label %L248, !prof !1
L248:
  br label %L174  ; bound check
L249:
  store i32 %t461, ptr %of_name_s12120  ; assignment
  ; [sparrow-metrics.adb:146:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t468 = add i32 0, 1
  %t469 = load atomic volatile i32, ptr @sparrow__metrics__series_total seq_cst, align 4
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.470 = icmp sgt i32 %t468, %t469
  br i1 %Index.range.null.470, label %L253, label %L250, !prof !5  ; -> loop.exit / loop.init
L250:
  store i32 %t468, ptr %index_s12124
  %iteration.mark.471 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L251
L251:
  %t472 = load i32, ptr %index_s12124
  ; [sparrow-metrics.adb:147:13]
  ; IF statement
  ; -- evaluate condition
  %t474 = load i32, ptr %index_s12124, !range !9
  %index.below.first.475 = icmp slt i32 %t474, 1
  %index.above.last.476 = icmp sgt i32 %t474, 4096
  %t477 = or i1 %index.below.first.475, %index.above.last.476
  br i1 %t477, label %L255, label %L256, !prof !0
L255:
  br label %L174  ; index check failed
L256:
  %t478 = zext i32 %t474 to i64
  %elt.offset.479 = sub nsw i64 %t478, 1  ; index - A'FIRST
  %a.elt.addr.480 = getelementptr inbounds [24 x i8], ptr @sparrow__metrics__series_table, i64 %elt.offset.479  ; &A (I) (composite component)
  %t481 = getelementptr i8, ptr %a.elt.addr.480, i64 0  ; field
  %t482 = load i32, ptr %t481  ; .Family
  %t483 = load i32, ptr %found_s12121, !range !9
  %t484 = icmp eq i32 %t482, %t483
  %t485 = zext i1 %t484 to i8
  %t486 = icmp ne i8 %t485, 0
  br label %Landthen_check259
Landthen_check259:
  br i1 %t486, label %Landthen_right257, label %Landthen_done258
Landthen_right257:
  %t488 = load i32, ptr %index_s12124, !range !9
  %index.below.first.489 = icmp slt i32 %t488, 1
  %index.above.last.490 = icmp sgt i32 %t488, 4096
  %t491 = or i1 %index.below.first.489, %index.above.last.490
  br i1 %t491, label %L260, label %L261, !prof !0
L260:
  br label %L174  ; index check failed
L261:
  %t492 = zext i32 %t488 to i64
  %elt.offset.493 = sub nsw i64 %t492, 1  ; index - A'FIRST
  %a.elt.addr.494 = getelementptr inbounds [24 x i8], ptr @sparrow__metrics__series_table, i64 %elt.offset.493  ; &A (I) (composite component)
  %t495 = getelementptr i8, ptr %a.elt.addr.494, i64 4  ; field
  %t496 = load {ptr, ptr}, ptr %t495  ; .Set
  %a.data.498 = extractvalue {ptr, ptr} %t496, 0
  %t499 = icmp eq ptr %a.data.498, null
  br i1 %t499, label %L262, label %L263, !prof !0
L262:
  br label %L174  ; access check (null dereference)
L263:
  %t500 = load {ptr, ptr}, ptr %set_s12118
  %a.bounds.501 = extractvalue {ptr, ptr} %t496, 1
  %a1.first.addr.502 = getelementptr inbounds i32, ptr %a.bounds.501, i32 0
  %a1.first.503 = load i32, ptr %a1.first.addr.502
  %a1.last.addr.504 = getelementptr inbounds i32, ptr %a.bounds.501, i32 1
  %a1.last.505 = load i32, ptr %a1.last.addr.504
  %t506 = sext i32 %a1.first.503 to i64
  %t507 = sext i32 %a1.last.505 to i64
  %t508 = sub i64 %t507, %t506
  %t509 = add i64 %t508, 1
  %t510 = icmp sgt i64 %t506, %t507
  %t511 = select i1 %t510, i64 0, i64 %t509
  %a.bounds.512 = extractvalue {ptr, ptr} %t500, 1
  %a1.first.addr.513 = getelementptr inbounds i32, ptr %a.bounds.512, i32 0
  %a1.first.514 = load i32, ptr %a1.first.addr.513
  %a1.last.addr.515 = getelementptr inbounds i32, ptr %a.bounds.512, i32 1
  %a1.last.516 = load i32, ptr %a1.last.addr.515
  %t517 = sext i32 %a1.first.514 to i64
  %t518 = sext i32 %a1.last.516 to i64
  %t519 = sub i64 %t518, %t517
  %t520 = add i64 %t519, 1
  %t521 = icmp sgt i64 %t517, %t518
  %t522 = select i1 %t521, i64 0, i64 %t520
  %t523 = icmp eq i64 %t511, %t522
  %a.data.524 = extractvalue {ptr, ptr} %t496, 0
  %a.data.525 = extractvalue {ptr, ptr} %t500, 0
  %t526 = icmp eq i64 %t511, 0
  %t527 = icmp eq i64 %t522, 0
  %t528 = and i1 %t526, %t527
  store i1 %t523, ptr %t529
  br i1 %t523, label %L264, label %L265
L264:
  %t530 = call i32 @memcmp (ptr %a.data.524, ptr %a.data.525, i64 %t511)
  %t531 = icmp eq i32 %t530, 0
  store i1 %t531, ptr %t529
  br label %L265
L265:
  %t532 = load i1, ptr %t529
  %t533 = or i1 %t528, %t532
  %t534 = zext i1 %t533 to i8
  %t535 = icmp ne i8 %t534, 0
  br label %Landthen_merge266
Landthen_merge266:
  br label %Landthen_done258
Landthen_done258:
  %t536 = phi i1 [ false, %Landthen_check259 ], [ %t535, %Landthen_merge266 ]
  %t537 = zext i1 %t536 to i8
  %t538 = icmp ne i8 %t537, 0
  br i1 %t538, label %L267, label %L268  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L267:
  ; [sparrow-metrics.adb:148:16]
  ; ASSIGN First :=
  %t540 = load i32, ptr %index_s12124, !range !9
  %index.below.first.541 = icmp slt i32 %t540, 1
  %index.above.last.542 = icmp sgt i32 %t540, 4096
  %t543 = or i1 %index.below.first.541, %index.above.last.542
  br i1 %t543, label %L269, label %L270, !prof !0
L269:
  br label %L174  ; index check failed
L270:
  %t544 = zext i32 %t540 to i64
  %elt.offset.545 = sub nsw i64 %t544, 1  ; index - A'FIRST
  %a.elt.addr.546 = getelementptr inbounds [24 x i8], ptr @sparrow__metrics__series_table, i64 %elt.offset.545  ; &A (I) (composite component)
  %t547 = getelementptr i8, ptr %a.elt.addr.546, i64 20  ; field
  %t548 = load i32, ptr %t547  ; .First
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t548, ptr %first_s12119  ; assignment
  ; [sparrow-metrics.adb:149:16]
  ; RETURN from Find_Or_Add
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L268:
  br label %L254
  ; -- END IF
L254:
  br label %L252
L252:
  %Index.at.last.551 = icmp eq i32 %t472, %t469
  br i1 %Index.at.last.551, label %L253, label %L271  ; -> loop.exit / loop.inc
L271:
  %t552 = add nsw i32 %t472, 1
  store i32 %t552, ptr %index_s12124
  br label %L251
L253:
  ; [sparrow-metrics.adb:153:10]
  ; IF statement
  ; -- evaluate condition
  %t553 = load atomic volatile i32, ptr @sparrow__metrics__series_total seq_cst, align 4
  %t555 = icmp eq i32 %t553, 4096
  %t556 = zext i1 %t555 to i8
  %t557 = icmp ne i8 %t556, 0
  br label %Lorelse_check275
Lorelse_check275:
  br i1 %t557, label %Lorelse_done274, label %Lorelse_right273
Lorelse_right273:
  %t558 = load i32, ptr @sparrow__metrics__cell_total
  %t559 = load i32, ptr %width_s12122, !range !7
  %t561 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t558, i32 %t559)
  %t562 = extractvalue {i32, i1} %t561, 0
  %t563 = extractvalue {i32, i1} %t561, 1
  br i1 %t563, label %L276, label %L277, !prof !0
L276:
  br label %L174  ; arithmetic overflow
L277:
  %t565 = icmp sgt i32 %t562, 32768
  %t566 = zext i1 %t565 to i8
  %t567 = icmp ne i8 %t566, 0
  br label %Lorelse_merge278
Lorelse_merge278:
  br label %Lorelse_done274
Lorelse_done274:
  %t568 = phi i1 [ true, %Lorelse_check275 ], [ %t567, %Lorelse_merge278 ]
  %t569 = zext i1 %t568 to i8
  %t570 = icmp ne i8 %t569, 0
  br i1 %t570, label %L279, label %L280  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L279:
  ; [sparrow-metrics.adb:154:13]
  ; RAISE sparrow__metrics__invalid_metric
  ; apply To_String (function)
  %t571 = getelementptr [12 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.572 = insertvalue {ptr, ptr} undef, ptr %t571, 0
  %fat.573 = insertvalue {ptr, ptr} %fat.data.572, ptr @.bnd14, 1
  %t574 = load {ptr, ptr}, ptr %name_s12114
  %t575 = getelementptr [33 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.576 = insertvalue {ptr, ptr} undef, ptr %t575, 0
  %fat.577 = insertvalue {ptr, ptr} %fat.data.576, ptr @.bnd15, 1
  %a.bounds.578 = extractvalue {ptr, ptr} %fat.573, 1
  %a1.first.addr.579 = getelementptr inbounds i32, ptr %a.bounds.578, i32 0
  %a1.first.580 = load i32, ptr %a1.first.addr.579
  %a1.last.addr.581 = getelementptr inbounds i32, ptr %a.bounds.578, i32 1
  %a1.last.582 = load i32, ptr %a1.last.addr.581
  %a.data.583 = extractvalue {ptr, ptr} %fat.573, 0
  %a.bounds.584 = extractvalue {ptr, ptr} %t574, 1
  %a1.first.addr.585 = getelementptr inbounds i32, ptr %a.bounds.584, i32 0
  %a1.first.586 = load i32, ptr %a1.first.addr.585
  %a1.last.addr.587 = getelementptr inbounds i32, ptr %a.bounds.584, i32 1
  %a1.last.588 = load i32, ptr %a1.last.addr.587
  %a.data.589 = extractvalue {ptr, ptr} %t574, 0
  %a.bounds.590 = extractvalue {ptr, ptr} %fat.577, 1
  %a1.first.addr.591 = getelementptr inbounds i32, ptr %a.bounds.590, i32 0
  %a1.first.592 = load i32, ptr %a1.first.addr.591
  %a1.last.addr.593 = getelementptr inbounds i32, ptr %a.bounds.590, i32 1
  %a1.last.594 = load i32, ptr %a1.last.addr.593
  %a.data.595 = extractvalue {ptr, ptr} %fat.577, 0
  %t596 = sext i32 %a1.first.580 to i64
  %t597 = sext i32 %a1.last.582 to i64
  %t598 = sub i64 %t597, %t596
  %t599 = add i64 %t598, 1
  %t600 = icmp sgt i64 %t596, %t597
  %t601 = select i1 %t600, i64 0, i64 %t599
  %t602 = sext i32 %a1.first.586 to i64
  %t603 = sext i32 %a1.last.588 to i64
  %t604 = sub i64 %t603, %t602
  %t605 = add i64 %t604, 1
  %t606 = icmp sgt i64 %t602, %t603
  %t607 = select i1 %t606, i64 0, i64 %t605
  %t608 = add i64 %t601, %t607
  %t609 = sext i32 %a1.first.592 to i64
  %t610 = sext i32 %a1.last.594 to i64
  %t611 = sub i64 %t610, %t609
  %t612 = add i64 %t611, 1
  %t613 = icmp sgt i64 %t609, %t610
  %t614 = select i1 %t613, i64 0, i64 %t612
  %t615 = add i64 %t608, %t614
  %t616 = icmp eq i64 %t601, 0
  %t617 = select i1 %t616, i32 %a1.first.586, i32 %a1.first.580  ; result low (null-left → right's low)
  %t618 = icmp eq i64 %t608, 0
  %t619 = select i1 %t618, i32 %a1.first.592, i32 %t617  ; result low (null-left → right's low)
  %t620 = sext i32 %t619 to i64
  %t621 = add i64 %t620, %t615
  %t622 = sub i64 %t621, 1  ; low + total_len - 1
  %t623 = sext i32 %a1.last.594 to i64
  %t624 = select i1 %t618, i64 %t623, i64 %t622  ; result high (null-left → right's high)
  %t625 = icmp ne i64 %t615, 0
  %t627 = sext i32 2147483647 to i64
  %t628 = icmp sgt i64 %t624, %t627
  %t629 = and i1 %t628, %t625  ; upper-bound check (non-null result)
  br i1 %t629, label %L281, label %L282, !prof !0
L281:
  br label %L174  ; catenation result upper bound exceeds index subtype
L282:
  %a.block.bytes.630 = add i64 %t615, 8  ; bounds and elements together
  %a.bounds.631 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.630)
  %a.data.632 = getelementptr i8, ptr %a.bounds.631, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.632, ptr %a.data.583, i64 %t601, i1 false)
  %t633 = getelementptr i8, ptr %a.data.632, i64 %t601
  call void @llvm.memcpy.p0.p0.i64(ptr %t633, ptr %a.data.589, i64 %t607, i1 false)
  %t634 = add i64 %t601, %t607  ; past operand 2
  %t635 = getelementptr i8, ptr %a.data.632, i64 %t634
  call void @llvm.memcpy.p0.p0.i64(ptr %t635, ptr %a.data.595, i64 %t614, i1 false)
  %t636 = trunc i64 %t624 to i32
  %a1.first.addr.637 = getelementptr inbounds i32, ptr %a.bounds.631, i32 0
  store i32 %t619, ptr %a1.first.addr.637
  %a1.last.addr.638 = getelementptr inbounds i32, ptr %a.bounds.631, i32 1
  store i32 %t636, ptr %a1.last.addr.638
  %fat.data.639 = insertvalue {ptr, ptr} undef, ptr %a.data.632, 0
  %fat.640 = insertvalue {ptr, ptr} %fat.data.639, ptr %a.bounds.631, 1
  %t641 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.640)
  call void @__ada_pend_message({ptr, ptr} %t641)
  %t642 = ptrtoint ptr @__exc.sparrow__metrics__invalid_metric to i64
  call void @__ada_raise(i64 %t642)  ; raise statement
  unreachable
L280:
  br label %L272
  ; -- END IF
L272:
  ; [sparrow-metrics.adb:156:10]
  ; ASSIGN First :=
  %t643 = load i32, ptr @sparrow__metrics__cell_total
  %t644 = add i32 0, 1
  %t646 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t643, i32 %t644)
  %t647 = extractvalue {i32, i1} %t646, 0
  %t648 = extractvalue {i32, i1} %t646, 1
  br i1 %t648, label %L283, label %L284, !prof !0
L283:
  br label %L174  ; arithmetic overflow
L284:
  %t652 = icmp sge i32 %t647, 1
  %t653 = icmp sle i32 %t647, 2147483647
  %t654 = and i1 %t652, %t653
  br i1 %t654, label %L286, label %L285, !prof !1
L285:
  br label %L174  ; bound check
L286:
  store i32 %t647, ptr %first_s12119  ; assignment
  ; [sparrow-metrics.adb:157:10]
  ; ASSIGN Cell_Total :=
  %t655 = load i32, ptr @sparrow__metrics__cell_total
  %t656 = load i32, ptr %width_s12122, !range !7
  %t658 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t655, i32 %t656)
  %t659 = extractvalue {i32, i1} %t658, 0
  %t660 = extractvalue {i32, i1} %t658, 1
  br i1 %t660, label %L287, label %L288, !prof !0
L287:
  br label %L174  ; arithmetic overflow
L288:
  %t664 = icmp sge i32 %t659, 0
  %t665 = icmp sle i32 %t659, 2147483647
  %t666 = and i1 %t664, %t665
  br i1 %t666, label %L290, label %L289, !prof !1
L289:
  br label %L174  ; bound check
L290:
  store i32 %t659, ptr @sparrow__metrics__cell_total  ; assignment
  ; [sparrow-metrics.adb:158:10]
  ; ASSIGN indexed/slice :=
  %t668 = load atomic volatile i32, ptr @sparrow__metrics__series_total seq_cst, align 4
  %t669 = add i32 0, 1
  %t671 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t668, i32 %t669)
  %t672 = extractvalue {i32, i1} %t671, 0
  %t673 = extractvalue {i32, i1} %t671, 1
  br i1 %t673, label %L291, label %L292, !prof !0
L291:
  br label %L174  ; arithmetic overflow
L292:
  %index.below.first.674 = icmp slt i32 %t672, 1
  %index.above.last.675 = icmp sgt i32 %t672, 4096
  %t676 = or i1 %index.below.first.674, %index.above.last.675
  br i1 %t676, label %L293, label %L294, !prof !0
L293:
  br label %L174  ; index check failed
L294:
  %t677 = zext i32 %t672 to i64
  %elt.offset.678 = sub nsw i64 %t677, 1  ; index - A'FIRST
  %a.elt.addr.679 = getelementptr inbounds [24 x i8], ptr @sparrow__metrics__series_table, i64 %elt.offset.678  ; &A (I) (composite component)
  %t681 = getelementptr i8, ptr %t680, i64 0  ; field
  %t682 = load i32, ptr %found_s12121, !range !9
  %t685 = icmp sge i32 %t682, 1
  %t686 = icmp sle i32 %t682, 2147483647
  %t687 = and i1 %t685, %t686
  br i1 %t687, label %L296, label %L295, !prof !1
L295:
  br label %L174  ; bound check
L296:
  store i32 %t682, ptr %t681
  %t688 = getelementptr i8, ptr %t680, i64 4  ; field
  %t689 = load {ptr, ptr}, ptr %set_s12118
  %a.bounds.690 = extractvalue {ptr, ptr} %t689, 1
  %a1.first.addr.691 = getelementptr inbounds i32, ptr %a.bounds.690, i32 0
  %a1.first.692 = load i32, ptr %a1.first.addr.691
  %a1.last.addr.693 = getelementptr inbounds i32, ptr %a.bounds.690, i32 1
  %a1.last.694 = load i32, ptr %a1.last.addr.693
  %t695 = icmp sgt i32 %a1.first.692, %a1.last.694
  br i1 %t695, label %L297, label %L298
L298:
  %t698 = icmp sge i32 %a1.first.692, 1
  %t699 = icmp sle i32 %a1.first.692, 2147483647
  %t700 = and i1 %t698, %t699
  br i1 %t700, label %L300, label %L299, !prof !1
L299:
  br label %L174  ; bound check
L300:
  %t703 = icmp sge i32 %a1.last.694, 1
  %t704 = icmp sle i32 %a1.last.694, 2147483647
  %t705 = and i1 %t703, %t704
  br i1 %t705, label %L302, label %L301, !prof !1
L301:
  br label %L174  ; bound check
L302:
  br label %L297
L297:
  %t706 = sext i32 %a1.first.692 to i64
  %t707 = sext i32 %a1.last.694 to i64
  %t708 = sub i64 %t707, %t706
  %t709 = add i64 %t708, 1
  %t710 = icmp sgt i64 %t706, %t707
  %t711 = select i1 %t710, i64 0, i64 %t709
  %a.data.712 = extractvalue {ptr, ptr} %t689, 0
  %t713 = add i64 %t711, 8  ; the bounds lead the elements
  %t714 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t713)  ; collection pool
  %t715 = getelementptr i8, ptr %t714, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t715, ptr %a.data.712, i64 %t711, i1 false)
  %a1.first.addr.716 = getelementptr inbounds i32, ptr %t714, i32 0
  store i32 %a1.first.692, ptr %a1.first.addr.716
  %a1.last.addr.717 = getelementptr inbounds i32, ptr %t714, i32 1
  store i32 %a1.last.694, ptr %a1.last.addr.717
  %fat.data.718 = insertvalue {ptr, ptr} undef, ptr %t715, 0
  %fat.719 = insertvalue {ptr, ptr} %fat.data.718, ptr %t714, 1
  store {ptr, ptr} %fat.719, ptr %t688
  %t720 = getelementptr i8, ptr %t680, i64 20  ; field
  %t721 = load i32, ptr %first_s12119, !range !7
  store i32 %t721, ptr %t720
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.679, ptr %t680, i64 24, i1 false)
  ; [sparrow-metrics.adb:159:10]
  ; ASSIGN Series_Total :=
  %t723 = load atomic volatile i32, ptr @sparrow__metrics__series_total seq_cst, align 4
  %t724 = add i32 0, 1
  %t726 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t723, i32 %t724)
  %t727 = extractvalue {i32, i1} %t726, 0
  %t728 = extractvalue {i32, i1} %t726, 1
  br i1 %t728, label %L303, label %L304, !prof !0
L303:
  br label %L174  ; arithmetic overflow
L304:
  %t732 = icmp sge i32 %t727, 0
  %t733 = icmp sle i32 %t727, 2147483647
  %t734 = and i1 %t732, %t733
  br i1 %t734, label %L306, label %L305, !prof !1
L305:
  br label %L174  ; bound check
L306:
  store atomic volatile i32 %t727, ptr @sparrow__metrics__series_total seq_cst, align 4  ; assignment
  %ss.mark.held.735 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.735)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Declare_Series
  ; [sparrow-metrics.adb:164:4]
; ============================================================
define i32 @sparrow__metrics__declare_series_s3909651240({ptr, ptr} %p0, {ptr, ptr} %p1, i8 %p2, {ptr, ptr} %p3, {ptr, ptr} %p4) personality ptr @__ada_personality {
entry:
  %name_s12126 = alloca {ptr, ptr}
  %help_s12127 = alloca {ptr, ptr}
  %kind_s12128 = alloca i8
  %set_s12129 = alloca {ptr, ptr}
  %bounds_s12130 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %first_s12131 = alloca i32
  %of_name_s12132 = alloca i32
  %t109 = alloca i32  ; copy-in/copy-out temp
  %t112 = alloca i32  ; copy-in/copy-out temp
  %t120 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L308, label %L307, !prof !1  ; stack extent probe
L307:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L308
L308:
  store {ptr, ptr} %p0, ptr %name_s12126
  store {ptr, ptr} %p1, ptr %help_s12127
  store i8 %p2, ptr %kind_s12128
  store {ptr, ptr} %p3, ptr %set_s12129
  store {ptr, ptr} %p4, ptr %bounds_s12130
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-metrics.adb:171:7]
  ; VAR First : i32
  ; [sparrow-metrics.adb:172:7]
  ; VAR Of_Name : i32
  ; [sparrow-metrics.adb:174:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Valid_Name (function)
  %t7 = load {ptr, ptr}, ptr %name_s12126
  %t9 = call i8 @sparrow__metrics__valid_name_s3688185763({ptr, ptr} %t7, i8 1)
  %t11 = icmp ne i8 %t9, 0
  %t12 = xor i1 %t11, 1
  %t10 = zext i1 %t12 to i8
  %t13 = icmp ne i8 %t10, 0
  br i1 %t13, label %L310, label %L311  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L310:
  ; [sparrow-metrics.adb:175:10]
  ; RAISE sparrow__metrics__invalid_metric
  ; apply To_String (function)
  %t14 = getelementptr [13 x i8], ptr @.str14, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd16, 1
  %t17 = load {ptr, ptr}, ptr %name_s12126
  %t18 = getelementptr [1 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.19 = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat.20 = insertvalue {ptr, ptr} %fat.data.19, ptr @.bnd17, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.27 = extractvalue {ptr, ptr} %t17, 1
  %a1.first.addr.28 = getelementptr inbounds i32, ptr %a.bounds.27, i32 0
  %a1.first.29 = load i32, ptr %a1.first.addr.28
  %a1.last.addr.30 = getelementptr inbounds i32, ptr %a.bounds.27, i32 1
  %a1.last.31 = load i32, ptr %a1.last.addr.30
  %a.data.32 = extractvalue {ptr, ptr} %t17, 0
  %a.bounds.33 = extractvalue {ptr, ptr} %fat.20, 1
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.33, i32 0
  %a1.first.35 = load i32, ptr %a1.first.addr.34
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.33, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %a.data.38 = extractvalue {ptr, ptr} %fat.20, 0
  %t39 = sext i32 %a1.first to i64
  %t40 = sext i32 %a1.last to i64
  %t41 = sub i64 %t40, %t39
  %t42 = add i64 %t41, 1
  %t43 = icmp sgt i64 %t39, %t40
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t45 = sext i32 %a1.first.29 to i64
  %t46 = sext i32 %a1.last.31 to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t51 = add i64 %t44, %t50
  %t52 = sext i32 %a1.first.35 to i64
  %t53 = sext i32 %a1.last.37 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t58 = add i64 %t51, %t57
  %t59 = icmp eq i64 %t44, 0
  %t60 = select i1 %t59, i32 %a1.first.29, i32 %a1.first  ; result low (null-left → right's low)
  %t61 = icmp eq i64 %t51, 0
  %t62 = select i1 %t61, i32 %a1.first.35, i32 %t60  ; result low (null-left → right's low)
  %t63 = sext i32 %t62 to i64
  %t64 = add i64 %t63, %t58
  %t65 = sub i64 %t64, 1  ; low + total_len - 1
  %t66 = sext i32 %a1.last.37 to i64
  %t67 = select i1 %t61, i64 %t66, i64 %t65  ; result high (null-left → right's high)
  %t68 = icmp ne i64 %t58, 0
  %t70 = sext i32 2147483647 to i64
  %t71 = icmp sgt i64 %t67, %t70
  %t72 = and i1 %t71, %t68  ; upper-bound check (non-null result)
  br i1 %t72, label %L312, label %L313, !prof !0
L312:
  br label %L314
L314:
  %t73 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t73)  ; catenation result upper bound exceeds index subtype
  unreachable
L313:
  %a.block.bytes = add i64 %t58, 8  ; bounds and elements together
  %a.bounds.75 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.76 = getelementptr i8, ptr %a.bounds.75, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.76, ptr %a.data, i64 %t44, i1 false)
  %t77 = getelementptr i8, ptr %a.data.76, i64 %t44
  call void @llvm.memcpy.p0.p0.i64(ptr %t77, ptr %a.data.32, i64 %t50, i1 false)
  %t78 = add i64 %t44, %t50  ; past operand 2
  %t79 = getelementptr i8, ptr %a.data.76, i64 %t78
  call void @llvm.memcpy.p0.p0.i64(ptr %t79, ptr %a.data.38, i64 %t57, i1 false)
  %t80 = trunc i64 %t67 to i32
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  store i32 %t62, ptr %a1.first.addr.81
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  store i32 %t80, ptr %a1.last.addr.82
  %fat.data.83 = insertvalue {ptr, ptr} undef, ptr %a.data.76, 0
  %fat.84 = insertvalue {ptr, ptr} %fat.data.83, ptr %a.bounds.75, 1
  %t85 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.84)
  call void @__ada_pend_message({ptr, ptr} %t85)
  %t86 = ptrtoint ptr @__exc.sparrow__metrics__invalid_metric to i64
  call void @__ada_raise(i64 %t86)  ; raise statement
  unreachable
L311:
  br label %L309
  ; -- END IF
L309:
  ; [sparrow-metrics.adb:177:7]
  ; CALL Find_Or_Add
  ; apply Find_Or_Add (procedure)
  %t87 = load {ptr, ptr}, ptr %name_s12126
  %t88 = load {ptr, ptr}, ptr %help_s12127
  %t89 = load i8, ptr %kind_s12128, !range !10
  %t90 = load {ptr, ptr}, ptr %bounds_s12130
  ; apply Str (type conversion)
  %t91 = load {ptr, ptr}, ptr %set_s12129
  %a.bounds.92 = extractvalue {ptr, ptr} %t91, 1
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.92, i32 0
  %a1.first.94 = load i32, ptr %a1.first.addr.93
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.92, i32 1
  %a1.last.96 = load i32, ptr %a1.last.addr.95
  %t99 = icmp sle i32 %a1.first.94, %a1.last.96
  %t100 = icmp slt i32 %a1.first.94, 1
  %t101 = icmp sgt i32 %a1.first.94, 2147483647
  %t102 = or i1 %t100, %t101  ; low bound outside index subtype
  %t103 = icmp slt i32 %a1.last.96, 1
  %t104 = icmp sgt i32 %a1.last.96, 2147483647
  %t105 = or i1 %t103, %t104  ; high bound outside index subtype
  %t106 = or i1 %t102, %t105
  %t107 = and i1 %t99, %t106  ; non-null dim bound outside index subtype
  br i1 %t107, label %L315, label %L316, !prof !0
L315:
  br label %L314  ; array bound outside target index subtype
L316:
  %t110 = load i32, ptr %first_s12131
  store i32 %t110, ptr %t109  ; copy-in
  %t113 = load i32, ptr %of_name_s12132
  store i32 %t113, ptr %t112  ; copy-in
  %t114 = load i1, ptr @sparrow__metrics__registry__find_or_add_s2308362402.elab  ; access-before-elaboration flag of Find_Or_Add
  br i1 %t114, label %L318, label %L317, !prof !1
L317:
  br label %L319
L319:
  %t115 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t115)  ; subprogram body not yet elaborated
  unreachable
L318:
  %t117 = add i32 0, 0  ; static level
  %t118 = getelementptr i8, ptr @sparrow__metrics__registry, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t117, ptr %t118 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__metrics__registry)
  %t119 = call ptr @__ada_master_current()
  store ptr %t119, ptr %t120
  br label %L321
L323:
  %t121 = load ptr, ptr %t120
  call void @__ada_master_unwind(ptr %t121)
  br label %L322
L321:
  invoke void @sparrow__metrics__registry__find_or_add_s2308362402(ptr @sparrow__metrics__registry, {ptr, ptr} %t87, {ptr, ptr} %t88, i8 %t89, {ptr, ptr} %t90, {ptr, ptr} %t91, ptr %t109, ptr %t112)
          to label %L325 unwind label %L324
L325:
  %t122 = load i32, ptr %t109  ; copy-out
  %t125 = icmp sge i32 %t122, 1
  %t126 = icmp sle i32 %t122, 2147483647
  %t127 = and i1 %t125, %t126
  br i1 %t127, label %L327, label %L326, !prof !1
L326:
  %t128 = ptrtoint ptr @__exc.constraint_error to i64
  %t129 = inttoptr i64 %t128 to ptr
  store ptr %t129, ptr @__current_exception  ; bound check
  %t130 = load ptr, ptr @__pending_detail
  store ptr %t130, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L323
L327:
  store i32 %t122, ptr %first_s12131  ; OUT param copy-back
  %t131 = load i32, ptr %t112  ; copy-out
  %t134 = icmp sge i32 %t131, 1
  %t135 = icmp sle i32 %t131, 2147483647
  %t136 = and i1 %t134, %t135
  br i1 %t136, label %L329, label %L328, !prof !1
L328:
  %t137 = ptrtoint ptr @__exc.constraint_error to i64
  %t138 = inttoptr i64 %t137 to ptr
  store ptr %t138, ptr @__current_exception  ; bound check
  %t139 = load ptr, ptr @__pending_detail
  store ptr %t139, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L323
L329:
  store i32 %t131, ptr %of_name_s12132  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr @sparrow__metrics__registry)
  br label %L320
L324:
  %t140 = landingpad { ptr, i32 }
          cleanup
  br label %L323
L322:
  call void @__ada_prot_unlock(ptr @sparrow__metrics__registry)
  call void @__ada_reraise()
  unreachable
L320:
  ; [sparrow-metrics.adb:178:7]
  ; RETURN from Declare_Series
  %t141 = load i32, ptr %first_s12131
  ; bound check omitted: the operands confine the value to POSITIVE
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t141
}


; ============================================================
; FUNCTION New_Counter
  ; [sparrow-metrics.adb:184:4]
; ============================================================
define i32 @sparrow__metrics__new_counter_s3888113420({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %name_s12133 = alloca {ptr, ptr}
  %help_s12134 = alloca {ptr, ptr}
  %with_labels_s12135 = alloca {ptr, ptr}
  %t5 = alloca [4 x i8]  ; record aggregate
  %t13 = alloca [1 x double]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  store {ptr, ptr} %p0, ptr %name_s12133
  store {ptr, ptr} %p1, ptr %help_s12134
  store {ptr, ptr} %p2, ptr %with_labels_s12135
  ; [sparrow-metrics.adb:185:6]
  ; RETURN from New_Counter
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  ; apply Declare_Series (function)
  %t7 = load {ptr, ptr}, ptr %name_s12133
  %t8 = load {ptr, ptr}, ptr %help_s12134
  %t10 = load {ptr, ptr}, ptr %with_labels_s12135
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 0, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t23 = call i32 @sparrow__metrics__declare_series_s3909651240({ptr, ptr} %t7, {ptr, ptr} %t8, i8 0, {ptr, ptr} %t10, {ptr, ptr} %fat)
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 32768
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L333, label %L332, !prof !1
L332:
  br label %L334
L334:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; bound check
  unreachable
L333:
  store i32 %t23, ptr %t6
  %t30 = load i32, ptr %t5, align 1  ; the result travels in registers
  ret i32 %t30
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-metrics.adb:187:4]
; ============================================================
define void @sparrow__metrics__add_s3350884508(ptr nonnull readonly nocapture dereferenceable(4) %p0, i32 %p1) {
entry:
  %amount_s12137 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L336, label %L335, !prof !1  ; stack extent probe
L335:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L336
L336:
  %this_s12136 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %amount_s12137
  ; [sparrow-metrics.adb:188:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12136, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .First
  %t8 = add i32 0, 0
  %t9 = icmp ne i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L338, label %L339  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L338:
  ; [sparrow-metrics.adb:189:10]
  ; CALL Add
  ; apply Add (procedure)
  %t15 = getelementptr i8, ptr %this_s12136, i64 0  ; field
  %t16 = load i32, ptr %t15  ; .First
  %index.below.first = icmp slt i32 %t16, 1
  %index.above.last = icmp sgt i32 %t16, 32768
  %t19 = or i1 %index.below.first, %index.above.last
  br i1 %t19, label %L340, label %L341, !prof !0
L340:
  br label %L342
L342:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; index check failed
  unreachable
L341:
  %t21 = zext i32 %t16 to i64
  %elt.offset = sub nsw i64 %t21, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset  ; &A (I)
  %t12 = getelementptr i8, ptr %a.elt.addr, i64 0  ; 'Access
  ; apply Long (type conversion)
  ; apply Cell (type conversion)
  %t24 = load i32, ptr %amount_s12137, !range !9
  ; bound check omitted: the operands confine the value to Atomic_Count
  %t25 = sext i32 %t24 to i64
  ; bound check omitted: the operands confine the value to Long
  %t26 = add i32 1, 0  ; static level of the master in hand
  %t27 = add i32 %t26, 1  ; the callee's activation level
  %t28 = add i32 0, 0  ; static level
  call void @sparrow__os__add_s2912189042(ptr %t12, i64 %t25, i32 %t27, i32 %t28)
  br label %L337
L339:
  br label %L337
  ; -- END IF
L337:
  ret void
}


; ============================================================
; FUNCTION Value
  ; [sparrow-metrics.adb:193:4]
; ============================================================
define i64 @sparrow__metrics__value_s2204764152(ptr nonnull readonly nocapture dereferenceable(4) %p0) inlinehint {
entry:
  %this_s12138 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-metrics.adb:194:7]
  ; RETURN from Value
  ; [sparrow-metrics.adb:194:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %this_s12138, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .First
  %t8 = add i32 0, 0
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L346, label %L347  ; IF expression condition
L346:
  %t12 = add i32 0, 0
  %t13 = sext i32 %t12 to i64
  br label %L348
L348:
  br label %L345
L347:
  ; apply Long (type conversion)
  ; apply Cells (symbol)
  %t16 = getelementptr i8, ptr %this_s12138, i64 0  ; field
  %t17 = load i32, ptr %t16  ; .First
  %index.below.first = icmp slt i32 %t17, 1
  %index.above.last = icmp sgt i32 %t17, 32768
  %t20 = or i1 %index.below.first, %index.above.last
  br i1 %t20, label %L349, label %L350, !prof !0
L349:
  br label %L351
L351:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; index check failed
  unreachable
L350:
  %t22 = zext i32 %t17 to i64
  %elt.offset = sub nsw i64 %t22, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset  ; &A (I)
  %a.elt = load i64, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Long
  br label %L352
L352:
  br label %L345
L345:
  %t26 = phi i64 [ %t13, %L348 ], [ %a.elt, %L352 ]
  ret i64 %t26
}


; ============================================================
; FUNCTION New_Gauge
  ; [sparrow-metrics.adb:196:4]
; ============================================================
define i32 @sparrow__metrics__new_gauge_s4070558539({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %name_s12139 = alloca {ptr, ptr}
  %help_s12140 = alloca {ptr, ptr}
  %with_labels_s12141 = alloca {ptr, ptr}
  %t5 = alloca [4 x i8]  ; record aggregate
  %t13 = alloca [1 x double]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L354, label %L353, !prof !1  ; stack extent probe
L353:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L354
L354:
  store {ptr, ptr} %p0, ptr %name_s12139
  store {ptr, ptr} %p1, ptr %help_s12140
  store {ptr, ptr} %p2, ptr %with_labels_s12141
  ; [sparrow-metrics.adb:197:6]
  ; RETURN from New_Gauge
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  ; apply Declare_Series (function)
  %t7 = load {ptr, ptr}, ptr %name_s12139
  %t8 = load {ptr, ptr}, ptr %help_s12140
  %t10 = load {ptr, ptr}, ptr %with_labels_s12141
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 0, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t23 = call i32 @sparrow__metrics__declare_series_s3909651240({ptr, ptr} %t7, {ptr, ptr} %t8, i8 1, {ptr, ptr} %t10, {ptr, ptr} %fat)
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 32768
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L356, label %L355, !prof !1
L355:
  br label %L357
L357:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; bound check
  unreachable
L356:
  store i32 %t23, ptr %t6
  %t30 = load i32, ptr %t5, align 1  ; the result travels in registers
  ret i32 %t30
}


; ============================================================
; PROCEDURE Set
  ; [sparrow-metrics.adb:199:4]
; ============================================================
define void @sparrow__metrics__set_s3663832579(ptr nonnull readonly nocapture dereferenceable(4) %p0, i64 %p1) {
entry:
  %to_s12143 = alloca i64
  %this_s12142 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %to_s12143
  ; [sparrow-metrics.adb:200:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12142, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .First
  %t8 = add i32 0, 0
  %t9 = icmp ne i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L361, label %L362  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L361:
  ; [sparrow-metrics.adb:201:10]
  ; ASSIGN indexed/slice :=
  %t14 = getelementptr i8, ptr %this_s12142, i64 0  ; field
  %t15 = load i32, ptr %t14  ; .First
  %index.below.first = icmp slt i32 %t15, 1
  %index.above.last = icmp sgt i32 %t15, 32768
  %t18 = or i1 %index.below.first, %index.above.last
  br i1 %t18, label %L363, label %L364, !prof !0
L363:
  br label %L365
L365:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; index check failed
  unreachable
L364:
  %t20 = zext i32 %t15 to i64
  %elt.offset = sub nsw i64 %t20, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset  ; &A (I)
  ; apply Cell (type conversion)
  %t23 = load i64, ptr %to_s12143
  ; bound check omitted: the operands confine the value to Atomic_Count
  ; bound check omitted: the operands confine the value to Atomic_Count
  store i64 %t23, ptr %a.elt.addr  ; assignment
  br label %L360
L362:
  br label %L360
  ; -- END IF
L360:
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-metrics.adb:205:4]
; ============================================================
define void @sparrow__metrics__add_s3663832579(ptr nonnull readonly nocapture dereferenceable(4) %p0, i64 %p1) {
entry:
  %amount_s12145 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L367, label %L366, !prof !1  ; stack extent probe
L366:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L367
L367:
  %this_s12144 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %amount_s12145
  ; [sparrow-metrics.adb:206:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12144, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .First
  %t8 = add i32 0, 0
  %t9 = icmp ne i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L369, label %L370  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L369:
  ; [sparrow-metrics.adb:207:10]
  ; CALL Add
  ; apply Add (procedure)
  %t15 = getelementptr i8, ptr %this_s12144, i64 0  ; field
  %t16 = load i32, ptr %t15  ; .First
  %index.below.first = icmp slt i32 %t16, 1
  %index.above.last = icmp sgt i32 %t16, 32768
  %t19 = or i1 %index.below.first, %index.above.last
  br i1 %t19, label %L371, label %L372, !prof !0
L371:
  br label %L373
L373:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; index check failed
  unreachable
L372:
  %t21 = zext i32 %t16 to i64
  %elt.offset = sub nsw i64 %t21, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset  ; &A (I)
  %t12 = getelementptr i8, ptr %a.elt.addr, i64 0  ; 'Access
  ; apply Long (type conversion)
  ; apply Cell (type conversion)
  %t24 = load i64, ptr %amount_s12145
  ; bound check omitted: the operands confine the value to Atomic_Count
  ; bound check omitted: the operands confine the value to Long
  %t25 = add i32 1, 0  ; static level of the master in hand
  %t26 = add i32 %t25, 1  ; the callee's activation level
  %t27 = add i32 0, 0  ; static level
  call void @sparrow__os__add_s2912189042(ptr %t12, i64 %t24, i32 %t26, i32 %t27)
  br label %L368
L370:
  br label %L368
  ; -- END IF
L368:
  ret void
}


; ============================================================
; FUNCTION Value
  ; [sparrow-metrics.adb:211:4]
; ============================================================
define i64 @sparrow__metrics__value_s2719050921(ptr nonnull readonly nocapture dereferenceable(4) %p0) inlinehint {
entry:
  %this_s12146 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-metrics.adb:212:7]
  ; RETURN from Value
  ; [sparrow-metrics.adb:212:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %this_s12146, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .First
  %t8 = add i32 0, 0
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L377, label %L378  ; IF expression condition
L377:
  %t12 = add i32 0, 0
  %t13 = sext i32 %t12 to i64
  br label %L379
L379:
  br label %L376
L378:
  ; apply Long (type conversion)
  ; apply Cells (symbol)
  %t16 = getelementptr i8, ptr %this_s12146, i64 0  ; field
  %t17 = load i32, ptr %t16  ; .First
  %index.below.first = icmp slt i32 %t17, 1
  %index.above.last = icmp sgt i32 %t17, 32768
  %t20 = or i1 %index.below.first, %index.above.last
  br i1 %t20, label %L380, label %L381, !prof !0
L380:
  br label %L382
L382:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; index check failed
  unreachable
L381:
  %t22 = zext i32 %t17 to i64
  %elt.offset = sub nsw i64 %t22, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset  ; &A (I)
  %a.elt = load i64, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Long
  br label %L383
L383:
  br label %L376
L376:
  %t26 = phi i64 [ %t13, %L379 ], [ %a.elt, %L383 ]
  ret i64 %t26
}


; ============================================================
; FUNCTION New_Histogram
  ; [sparrow-metrics.adb:217:4]
; ============================================================
define i64 @sparrow__metrics__new_histogram_s2386800926({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3) {
entry:
  %name_s12147 = alloca {ptr, ptr}
  %help_s12148 = alloca {ptr, ptr}
  %bounds_s12149 = alloca {ptr, ptr}
  %with_labels_s12150 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %first_s12151 = alloca i32
  %t26 = alloca i8
  %index_s12198 = alloca i32  ; loop parameter
  %index_s12153 = alloca i32  ; loop parameter
  %t211 = alloca i1  ; whether the elements agree
  %t218 = alloca [8 x i8]  ; record aggregate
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
  store {ptr, ptr} %p0, ptr %name_s12147
  store {ptr, ptr} %p1, ptr %help_s12148
  store {ptr, ptr} %p2, ptr %bounds_s12149
  store {ptr, ptr} %p3, ptr %with_labels_s12150
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-metrics.adb:223:7]
  ; VAR First : i32
  ; [sparrow-metrics.adb:225:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = load {ptr, ptr}, ptr %bounds_s12149
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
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
  %t20 = add i32 0, 0
  %t22 = sext i32 %t20 to i64
  %t21 = icmp eq i64 %t19, %t22
  %t23 = zext i1 %t21 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Lorelse_check389
Lorelse_check389:
  br i1 %t24, label %Lorelse_done388, label %Lorelse_right387
Lorelse_right387:
  ; [sparrow-metrics.adb:226:18]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t26
  ; [sparrow-metrics.adb:226:18]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t28 = load {ptr, ptr}, ptr %bounds_s12149
  %a.bounds.29 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %t33 = load {ptr, ptr}, ptr %bounds_s12149
  %a.bounds.34 = extractvalue {ptr, ptr} %t33, 1
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t37 = add i32 0, 1
  %t39 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.36, i32 %t37)
  %t40 = extractvalue {i32, i1} %t39, 0
  %t41 = extractvalue {i32, i1} %t39, 1
  br i1 %t41, label %L392, label %L393, !prof !0
L392:
  br label %L394
L394:
  %t42 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t42)  ; arithmetic overflow
  unreachable
L393:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.31, %t40
  br i1 %Index.range.null, label %L398, label %L395, !prof !5  ; -> loop.exit / loop.init
L395:
  store i32 %a1.first.31, ptr %index_s12198
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L396
L396:
  %t45 = load i32, ptr %index_s12198
  ; -- the predicate, for this value of the loop parameter
  ; apply Bounds (symbol)
  %t46 = load {ptr, ptr}, ptr %bounds_s12149
  %a.data = extractvalue {ptr, ptr} %t46, 0
  %a.bounds.48 = extractvalue {ptr, ptr} %t46, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %t53 = load i32, ptr %index_s12198, !range !7
  %a.last = sext i32 %t53 to i64
  %t55 = sext i32 %a1.first.50 to i64
  %t56 = sext i32 %a1.last.52 to i64
  %index.offset = sub i64 %a.last, %t55  ; index - first
  %t58 = sub i64 %t56, %t55
  %t59 = add i64 %t58, 1
  %t60 = icmp slt i64 %t59, 1
  %index.room = select i1 %t60, i64 0, i64 %t59  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L399, label %L400, !prof !0
L399:
  br label %L394  ; index check failed
L400:
  %t63 = sext i32 %t53 to i64
  %t64 = sext i32 %a1.first.50 to i64
  %elt.offset = sub nsw i64 %t63, %t64  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds double, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load double, ptr %a.elt.addr  ; A (I)
  ; apply Bounds (symbol)
  %t68 = load {ptr, ptr}, ptr %bounds_s12149
  %a.data.69 = extractvalue {ptr, ptr} %t68, 0
  %a.bounds.70 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %t75 = load i32, ptr %index_s12198, !range !7
  %t76 = add i32 0, 1
  %t78 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t75, i32 %t76)
  %t79 = extractvalue {i32, i1} %t78, 0
  %t80 = extractvalue {i32, i1} %t78, 1
  br i1 %t80, label %L401, label %L402, !prof !0
L401:
  br label %L394  ; arithmetic overflow
L402:
  %a.last.81 = sext i32 %t79 to i64
  %t82 = sext i32 %a1.first.72 to i64
  %t83 = sext i32 %a1.last.74 to i64
  %index.offset.84 = sub i64 %a.last.81, %t82  ; index - first
  %t85 = sub i64 %t83, %t82
  %t86 = add i64 %t85, 1
  %t87 = icmp slt i64 %t86, 1
  %index.room.88 = select i1 %t87, i64 0, i64 %t86  ; the elements
  %index.outside.89 = icmp uge i64 %index.offset.84, %index.room.88
  br i1 %index.outside.89, label %L403, label %L404, !prof !0
L403:
  br label %L394  ; index check failed
L404:
  %t90 = sext i32 %t79 to i64
  %t91 = sext i32 %a1.first.72 to i64
  %elt.offset.92 = sub nsw i64 %t90, %t91  ; index - A'FIRST
  %a.elt.addr.93 = getelementptr inbounds double, ptr %a.data.69, i64 %elt.offset.92  ; &A (I)
  %a.elt.94 = load double, ptr %a.elt.addr.93  ; A (I)
  %t95 = fcmp oge double %a.elt, %a.elt.94
  %t96 = zext i1 %t95 to i8
  %t97 = icmp ne i8 %t96, 0
  br i1 %t97, label %L406, label %L405  ; the predicate decides / the domain goes on
L406:
  br label %L391
L405:
  br label %L397
L397:
  %Index.at.last = icmp eq i32 %t45, %t40
  br i1 %Index.at.last, label %L398, label %L407  ; -> loop.exit / loop.inc
L407:
  %t99 = add nsw i32 %t45, 1
  store i32 %t99, ptr %index_s12198
  br label %L396
L398:
  br label %L390
  ; -- the predicate decided the value before the domain ran out
L391:
  store i8 1, ptr %t26
  br label %L390
L390:
  %t100 = load i8, ptr %t26
  %t101 = icmp ne i8 %t100, 0
  br label %Lorelse_merge408
Lorelse_merge408:
  br label %Lorelse_done388
Lorelse_done388:
  %t102 = phi i1 [ true, %Lorelse_check389 ], [ %t101, %Lorelse_merge408 ]
  %t103 = zext i1 %t102 to i8
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L409, label %L410  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L409:
  ; [sparrow-metrics.adb:228:10]
  ; RAISE sparrow__metrics__invalid_metric
  ; apply To_String (function)
  %t105 = load {ptr, ptr}, ptr %name_s12147
  %t106 = getelementptr [26 x i8], ptr @.str16, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t106, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd18, 1
  %a.bounds.109 = extractvalue {ptr, ptr} %t105, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %a.data.114 = extractvalue {ptr, ptr} %t105, 0
  %a.bounds.115 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %a1.last.addr.118 = getelementptr inbounds i32, ptr %a.bounds.115, i32 1
  %a1.last.119 = load i32, ptr %a1.last.addr.118
  %a.data.120 = extractvalue {ptr, ptr} %fat, 0
  %t121 = sext i32 %a1.first.111 to i64
  %t122 = sext i32 %a1.last.113 to i64
  %t123 = sub i64 %t122, %t121
  %t124 = add i64 %t123, 1
  %t125 = icmp sgt i64 %t121, %t122
  %t126 = select i1 %t125, i64 0, i64 %t124
  %t127 = sext i32 %a1.first.117 to i64
  %t128 = sext i32 %a1.last.119 to i64
  %t129 = sub i64 %t128, %t127
  %t130 = add i64 %t129, 1
  %t131 = icmp sgt i64 %t127, %t128
  %t132 = select i1 %t131, i64 0, i64 %t130
  %t133 = add i64 %t126, %t132
  %t134 = icmp eq i64 %t126, 0
  %t135 = select i1 %t134, i32 %a1.first.117, i32 %a1.first.111  ; result low (null-left → right's low)
  %t136 = sext i32 %t135 to i64
  %t137 = add i64 %t136, %t133
  %t138 = sub i64 %t137, 1  ; low + total_len - 1
  %t139 = sext i32 %a1.last.119 to i64
  %t140 = select i1 %t134, i64 %t139, i64 %t138  ; result high (null-left → right's high)
  %t141 = icmp ne i64 %t133, 0
  %t143 = sext i32 2147483647 to i64
  %t144 = icmp sgt i64 %t140, %t143
  %t145 = and i1 %t144, %t141  ; upper-bound check (non-null result)
  br i1 %t145, label %L411, label %L412, !prof !0
L411:
  br label %L394  ; catenation result upper bound exceeds index subtype
L412:
  %a.block.bytes = add i64 %t133, 8  ; bounds and elements together
  %a.bounds.147 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.148 = getelementptr i8, ptr %a.bounds.147, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.148, ptr %a.data.114, i64 %t126, i1 false)
  %t149 = getelementptr i8, ptr %a.data.148, i64 %t126
  call void @llvm.memcpy.p0.p0.i64(ptr %t149, ptr %a.data.120, i64 %t132, i1 false)
  %t150 = trunc i64 %t140 to i32
  %a1.first.addr.151 = getelementptr inbounds i32, ptr %a.bounds.147, i32 0
  store i32 %t135, ptr %a1.first.addr.151
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.147, i32 1
  store i32 %t150, ptr %a1.last.addr.152
  %fat.data.153 = insertvalue {ptr, ptr} undef, ptr %a.data.148, 0
  %fat.154 = insertvalue {ptr, ptr} %fat.data.153, ptr %a.bounds.147, 1
  %t155 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.154)
  call void @__ada_pend_message({ptr, ptr} %t155)
  %t156 = ptrtoint ptr @__exc.sparrow__metrics__invalid_metric to i64
  call void @__ada_raise(i64 %t156)  ; raise statement
  unreachable
L410:
  br label %L386
  ; -- END IF
L386:
  ; [sparrow-metrics.adb:230:7]
  ; ASSIGN First :=
  ; apply Declare_Series (function)
  %t157 = load {ptr, ptr}, ptr %name_s12147
  %t158 = load {ptr, ptr}, ptr %help_s12148
  %t160 = load {ptr, ptr}, ptr %with_labels_s12150
  %t161 = load {ptr, ptr}, ptr %bounds_s12149
  %t162 = call i32 @sparrow__metrics__declare_series_s3909651240({ptr, ptr} %t157, {ptr, ptr} %t158, i8 2, {ptr, ptr} %t160, {ptr, ptr} %t161)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t162, ptr %first_s12151  ; assignment
  ; [sparrow-metrics.adb:231:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t164 = add i32 0, 1
  %t165 = load atomic volatile i32, ptr @sparrow__metrics__family_total seq_cst, align 4
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.166 = icmp sgt i32 %t164, %t165
  br i1 %Index.range.null.166, label %L416, label %L413, !prof !5  ; -> loop.exit / loop.init
L413:
  store i32 %t164, ptr %index_s12153
  %iteration.mark.167 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L414
L414:
  %t168 = load i32, ptr %index_s12153
  ; [sparrow-metrics.adb:232:10]
  ; IF statement
  ; -- evaluate condition
  %t170 = load i32, ptr %index_s12153, !range !9
  %index.below.first = icmp slt i32 %t170, 1
  %index.above.last = icmp sgt i32 %t170, 256
  %t173 = or i1 %index.below.first, %index.above.last
  br i1 %t173, label %L418, label %L419, !prof !0
L418:
  br label %L394  ; index check failed
L419:
  %t174 = zext i32 %t170 to i64
  %elt.offset.175 = sub nsw i64 %t174, 1  ; index - A'FIRST
  %a.elt.addr.176 = getelementptr inbounds [49 x i8], ptr @sparrow__metrics__families, i64 %elt.offset.175  ; &A (I) (composite component)
  %t177 = getelementptr i8, ptr %a.elt.addr.176, i64 0  ; field
  %t178 = load {ptr, ptr}, ptr %t177  ; .Name
  %a.data.180 = extractvalue {ptr, ptr} %t178, 0
  %t181 = icmp eq ptr %a.data.180, null
  br i1 %t181, label %L420, label %L421, !prof !0
L420:
  br label %L394  ; access check (null dereference)
L421:
  %t182 = load {ptr, ptr}, ptr %name_s12147
  %a.bounds.183 = extractvalue {ptr, ptr} %t178, 1
  %a1.first.addr.184 = getelementptr inbounds i32, ptr %a.bounds.183, i32 0
  %a1.first.185 = load i32, ptr %a1.first.addr.184
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.183, i32 1
  %a1.last.187 = load i32, ptr %a1.last.addr.186
  %t188 = sext i32 %a1.first.185 to i64
  %t189 = sext i32 %a1.last.187 to i64
  %t190 = sub i64 %t189, %t188
  %t191 = add i64 %t190, 1
  %t192 = icmp sgt i64 %t188, %t189
  %t193 = select i1 %t192, i64 0, i64 %t191
  %a.bounds.194 = extractvalue {ptr, ptr} %t182, 1
  %a1.first.addr.195 = getelementptr inbounds i32, ptr %a.bounds.194, i32 0
  %a1.first.196 = load i32, ptr %a1.first.addr.195
  %a1.last.addr.197 = getelementptr inbounds i32, ptr %a.bounds.194, i32 1
  %a1.last.198 = load i32, ptr %a1.last.addr.197
  %t199 = sext i32 %a1.first.196 to i64
  %t200 = sext i32 %a1.last.198 to i64
  %t201 = sub i64 %t200, %t199
  %t202 = add i64 %t201, 1
  %t203 = icmp sgt i64 %t199, %t200
  %t204 = select i1 %t203, i64 0, i64 %t202
  %t205 = icmp eq i64 %t193, %t204
  %a.data.206 = extractvalue {ptr, ptr} %t178, 0
  %a.data.207 = extractvalue {ptr, ptr} %t182, 0
  %t208 = icmp eq i64 %t193, 0
  %t209 = icmp eq i64 %t204, 0
  %t210 = and i1 %t208, %t209
  store i1 %t205, ptr %t211
  br i1 %t205, label %L422, label %L423
L422:
  %t212 = call i32 @memcmp (ptr %a.data.206, ptr %a.data.207, i64 %t193)
  %t213 = icmp eq i32 %t212, 0
  store i1 %t213, ptr %t211
  br label %L423
L423:
  %t214 = load i1, ptr %t211
  %t215 = or i1 %t210, %t214
  %t216 = zext i1 %t215 to i8
  %t217 = icmp ne i8 %t216, 0
  br i1 %t217, label %L424, label %L425  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L424:
  ; [sparrow-metrics.adb:233:13]
  ; RETURN from New_Histogram
  %t219 = getelementptr i8, ptr %t218, i64 0  ; field
  %t220 = load i32, ptr %first_s12151, !range !7
  %t223 = icmp sge i32 %t220, 0
  %t224 = icmp sle i32 %t220, 32768
  %t225 = and i1 %t223, %t224
  br i1 %t225, label %L427, label %L426, !prof !1
L426:
  br label %L394  ; bound check
L427:
  store i32 %t220, ptr %t219
  %t226 = getelementptr i8, ptr %t218, i64 4  ; field
  %t227 = load i32, ptr %index_s12153, !range !9
  store i32 %t227, ptr %t226
  %t228 = load i64, ptr %t218, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t228
L425:
  br label %L417
  ; -- END IF
L417:
  br label %L415
L415:
  %Index.at.last.230 = icmp eq i32 %t168, %t165
  br i1 %Index.at.last.230, label %L416, label %L428  ; -> loop.exit / loop.inc
L428:
  %t231 = add nsw i32 %t168, 1
  store i32 %t231, ptr %index_s12153
  br label %L414
L416:
  ; [sparrow-metrics.adb:236:7]
  ; RAISE program_error
  %t232 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t232)  ; raise statement
  unreachable
}

  ; [sparrow-metrics.adb:239:4]
  ; CONST Largest_Sum : double
@sparrow__metrics__largest_sum = global double 0x42A05EF39B200000

; ============================================================
; PROCEDURE Observe
  ; [sparrow-metrics.adb:241:4]
; ============================================================
define void @sparrow__metrics__observe_s2889034727(ptr nonnull readonly nocapture dereferenceable(8) %p0, double %p1) {
entry:
  %item_s12156 = alloca double
  %bounds__renamed_addr_s12157 = alloca ptr  ; renamed address slot
  %t36 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %bucket_s12159 = alloca i32
  %clamped_s12160 = alloca double
  %index_s12161 = alloca i32  ; loop parameter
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
  %this_s12155 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store double %p1, ptr %item_s12156
  ; [sparrow-metrics.adb:242:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12155, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .First
  %t8 = add i32 0, 0
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Lorelse_check434
Lorelse_check434:
  br i1 %t11, label %Lorelse_done433, label %Lorelse_right432
Lorelse_right432:
  %t12 = load double, ptr %item_s12156
  %t13 = load double, ptr %item_s12156
  %t14 = fcmp une double %t12, %t13
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br label %Lorelse_merge435
Lorelse_merge435:
  br label %Lorelse_done433
Lorelse_done433:
  %t17 = phi i1 [ true, %Lorelse_check434 ], [ %t16, %Lorelse_merge435 ]
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L436, label %L437  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L436:
  ; [sparrow-metrics.adb:243:10]
  ; RETURN from Observe
  ret void
L437:
  br label %L431
  ; -- END IF
L431:
  ; [sparrow-metrics.adb:245:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %t22 = getelementptr i8, ptr %this_s12155, i64 4  ; field
  %t23 = load i32, ptr %t22  ; .Family
  %index.below.first = icmp slt i32 %t23, 1
  %index.above.last = icmp sgt i32 %t23, 256
  %t26 = or i1 %index.below.first, %index.above.last
  br i1 %t26, label %L438, label %L439, !prof !0
L438:
  br label %L440
L440:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index check failed
  unreachable
L439:
  %t28 = zext i32 %t23 to i64
  %elt.offset = sub nsw i64 %t28, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [49 x i8], ptr @sparrow__metrics__families, i64 %elt.offset  ; &A (I) (composite component)
  %t31 = getelementptr i8, ptr %a.elt.addr, i64 33  ; field
  %t32 = load {ptr, ptr}, ptr %t31  ; .Bounds
  %a.data = extractvalue {ptr, ptr} %t32, 0
  %t35 = icmp eq ptr %a.data, null
  br i1 %t35, label %L441, label %L442, !prof !0
L441:
  br label %L440  ; access check (null dereference)
L442:
  store {ptr, ptr} %t32, ptr %t36
  store ptr %t36, ptr %bounds__renamed_addr_s12157
  ; [sparrow-metrics.adb:247:10]
  ; VAR Bucket : i32
  %t38 = load ptr, ptr %bounds__renamed_addr_s12157  ; renamed address
  %fat = load {ptr, ptr}, ptr %t38
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 0 to i64
  %t54 = sext i32 2147483647 to i64
  %t55 = icmp sge i64 %t50, %t53
  %t56 = icmp sle i64 %t50, %t54
  %t57 = and i1 %t55, %t56
  br i1 %t57, label %L444, label %L443, !prof !1
L443:
  br label %L440  ; bound check
L444:
  %t58 = trunc i64 %t50 to i32
  store i32 %t58, ptr %bucket_s12159
  ; [sparrow-metrics.adb:248:10]
  ; CONST Clamped : double
  %t61 = fsub double 0.0, 0x42A05EF39B200000
  %t64 = load double, ptr %item_s12156
  %t65 = fcmp olt double 0x42A05EF39B200000, %t64
  %t62 = select i1 %t65, double 0x42A05EF39B200000, double %t64  ; 'MIN
  %t66 = fcmp ogt double %t61, %t62
  %t59 = select i1 %t66, double %t61, double %t62  ; 'MAX
  store double %t59, ptr %clamped_s12160
  ; [sparrow-metrics.adb:250:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t67 = load ptr, ptr %bounds__renamed_addr_s12157  ; renamed address
  %fat.68 = load {ptr, ptr}, ptr %t67
  %a.bounds.69 = extractvalue {ptr, ptr} %fat.68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.69, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.71, %a1.last.73
  br i1 %Index.range.null, label %L448, label %L445, !prof !5  ; -> loop.exit / loop.init
L445:
  store i32 %a1.first.71, ptr %index_s12161
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L446
L446:
  %t76 = load i32, ptr %index_s12161
  ; [sparrow-metrics.adb:251:13]
  ; IF statement
  ; -- evaluate condition
  %t77 = load double, ptr %item_s12156
  ; apply Bounds (symbol)
  %t78 = load ptr, ptr %bounds__renamed_addr_s12157  ; renamed address
  %fat.79 = load {ptr, ptr}, ptr %t78
  %a.data.80 = extractvalue {ptr, ptr} %fat.79, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %fat.79, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t86 = load i32, ptr %index_s12161, !range !7
  %t87 = sext i32 %t86 to i64
  %t88 = sext i32 %a1.first.83 to i64
  %elt.offset.89 = sub nsw i64 %t87, %t88  ; index - A'FIRST
  %a.elt.addr.90 = getelementptr inbounds double, ptr %a.data.80, i64 %elt.offset.89  ; &A (I)
  %a.elt = load double, ptr %a.elt.addr.90  ; A (I)
  %t92 = fcmp ole double %t77, %a.elt
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br i1 %t94, label %L450, label %L451  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L450:
  ; [sparrow-metrics.adb:252:16]
  ; ASSIGN Bucket :=
  %t95 = load i32, ptr %index_s12161, !range !7
  %t97 = load ptr, ptr %bounds__renamed_addr_s12157  ; renamed address
  %fat.98 = load {ptr, ptr}, ptr %t97
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.98, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %t103 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t95, i32 %a1.first.101)
  %t104 = extractvalue {i32, i1} %t103, 0
  %t105 = extractvalue {i32, i1} %t103, 1
  br i1 %t105, label %L452, label %L453, !prof !0
L452:
  br label %L440  ; arithmetic overflow
L453:
  %t109 = icmp sge i32 %t104, 0
  %t110 = icmp sle i32 %t104, 2147483647
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L455, label %L454, !prof !1
L454:
  br label %L440  ; bound check
L455:
  store i32 %t104, ptr %bucket_s12159  ; assignment
  ; [sparrow-metrics.adb:253:16]
  ; EXIT (innermost loop)
  br label %L448  ; unconditional exit
L451:
  br label %L449
  ; -- END IF
L449:
  br label %L447
L447:
  %Index.at.last = icmp eq i32 %t76, %a1.last.73
  br i1 %Index.at.last, label %L448, label %L456  ; -> loop.exit / loop.inc
L456:
  %t113 = add nsw i32 %t76, 1
  store i32 %t113, ptr %index_s12161
  br label %L446
L448:
  ; [sparrow-metrics.adb:256:10]
  ; CALL Add
  ; apply Add (procedure)
  %t117 = getelementptr i8, ptr %this_s12155, i64 0  ; field
  %t118 = load i32, ptr %t117  ; .First
  %t119 = load i32, ptr %bucket_s12159, !range !9
  %t121 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t118, i32 %t119)
  %t122 = extractvalue {i32, i1} %t121, 0
  %t123 = extractvalue {i32, i1} %t121, 1
  br i1 %t123, label %L457, label %L458, !prof !0
L457:
  br label %L440  ; arithmetic overflow
L458:
  %index.below.first.124 = icmp slt i32 %t122, 1
  %index.above.last.125 = icmp sgt i32 %t122, 32768
  %t126 = or i1 %index.below.first.124, %index.above.last.125
  br i1 %t126, label %L459, label %L460, !prof !0
L459:
  br label %L440  ; index check failed
L460:
  %t127 = zext i32 %t122 to i64
  %elt.offset.128 = sub nsw i64 %t127, 1  ; index - A'FIRST
  %a.elt.addr.129 = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset.128  ; &A (I)
  %t114 = getelementptr i8, ptr %a.elt.addr.129, i64 0  ; 'Access
  ; apply Long (type conversion)
  %t130 = add i32 0, 1
  ; bound check omitted: the operands confine the value to Long
  %t131 = sext i32 %t130 to i64
  %t132 = add i32 2, 0  ; static level of the master in hand
  %t133 = add i32 %t132, 1  ; the callee's activation level
  %t134 = add i32 0, 0  ; static level
  call void @sparrow__os__add_s2912189042(ptr %t114, i64 %t131, i32 %t133, i32 %t134)
  ; [sparrow-metrics.adb:257:10]
  ; CALL Add
  ; apply Add (procedure)
  %t138 = getelementptr i8, ptr %this_s12155, i64 0  ; field
  %t139 = load i32, ptr %t138  ; .First
  %t141 = load ptr, ptr %bounds__renamed_addr_s12157  ; renamed address
  %fat.142 = load {ptr, ptr}, ptr %t141
  %a.bounds.143 = extractvalue {ptr, ptr} %fat.142, 1
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.143, i32 0
  %a1.first.145 = load i32, ptr %a1.first.addr.144
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.143, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %t148 = sext i32 %a1.first.145 to i64
  %t149 = sext i32 %a1.last.147 to i64
  %t150 = sub i64 %t149, %t148
  %t151 = add i64 %t150, 1
  %t152 = icmp sgt i64 %t148, %t149
  %t153 = select i1 %t152, i64 0, i64 %t151
  %t155 = sext i32 %t139 to i64
  %t156 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t155, i64 %t153)
  %t157 = extractvalue {i64, i1} %t156, 0
  %t158 = extractvalue {i64, i1} %t156, 1
  br i1 %t158, label %L461, label %L462, !prof !0
L461:
  br label %L440  ; arithmetic overflow
L462:
  %t159 = add i32 0, 1
  %t161 = sext i32 %t159 to i64
  %t162 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t157, i64 %t161)
  %t163 = extractvalue {i64, i1} %t162, 0
  %t164 = extractvalue {i64, i1} %t162, 1
  br i1 %t164, label %L463, label %L464, !prof !0
L463:
  br label %L440  ; arithmetic overflow
L464:
  %t165 = trunc i64 %t163 to i32
  %index.below.first.166 = icmp slt i32 %t165, 1
  %index.above.last.167 = icmp sgt i32 %t165, 32768
  %t168 = or i1 %index.below.first.166, %index.above.last.167
  br i1 %t168, label %L465, label %L466, !prof !0
L465:
  br label %L440  ; index check failed
L466:
  %t169 = zext i32 %t165 to i64
  %elt.offset.170 = sub nsw i64 %t169, 1  ; index - A'FIRST
  %a.elt.addr.171 = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset.170  ; &A (I)
  %t135 = getelementptr i8, ptr %a.elt.addr.171, i64 0  ; 'Access
  ; apply Long (type conversion)
  ; apply Cell (type conversion)
  %t172 = load double, ptr %clamped_s12160
  %t174 = fmul double %t172, 0x412E848000000000
  %t175 = call double @llvm.round.f64(double %t174)
  %t176 = fcmp oge double %t175, 0xC3E0000000000000
  %t177 = fcmp olt double %t175, 0x43E0000000000000
  %t178 = and i1 %t176, %t177
  br i1 %t178, label %L468, label %L467, !prof !1
L467:
  br label %L440  ; real value outside the integer target's representation
L468:
  %t179 = fptosi double %t175 to i64
  ; bound check omitted: the operands confine the value to Long
  %t180 = add i32 2, 0  ; static level of the master in hand
  %t181 = add i32 %t180, 1  ; the callee's activation level
  %t182 = add i32 0, 0  ; static level
  call void @sparrow__os__add_s2912189042(ptr %t135, i64 %t179, i32 %t181, i32 %t182)
  ret void
}


; ============================================================
; PROCEDURE Observe
  ; [sparrow-metrics.adb:261:4]
; ============================================================
define void @sparrow__metrics__observe_s3896845488(ptr nonnull readonly nocapture dereferenceable(8) %p0, i64 %p1) {
entry:
  %elapsed_s12163 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L470, label %L469, !prof !1  ; stack extent probe
L469:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L470
L470:
  %this_s12162 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %elapsed_s12163
  ; [sparrow-metrics.adb:262:7]
  ; CALL Observe
  ; apply Observe (procedure)
  ; apply LONG_FLOAT (type conversion)
  %t6 = load i64, ptr %elapsed_s12163
  %t7 = sitofp i64 %t6 to double  ; fixed>float
  %t8 = fadd double 0.0, 0x3EE4F8B588E368F1  ; SMALL=1e-05
  %t9 = fmul double %t7, %t8  ; mantissa* SMALL
  call void @sparrow__metrics__observe_s2889034727(ptr %this_s12162, double %t9)
  ret void
}


; ============================================================
; FUNCTION Count
  ; [sparrow-metrics.adb:265:4]
; ============================================================
define i64 @sparrow__metrics__count_s3734066730(ptr nonnull readonly nocapture dereferenceable(8) %p0) {
entry:
  %total_s12165 = alloca i64
  %offset_s12166 = alloca i32  ; loop parameter
  %this_s12164 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-metrics.adb:266:7]
  ; VAR Total : i64
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t6 = sext i32 %t5 to i64
  store i64 %t6, ptr %total_s12165
  ; [sparrow-metrics.adb:268:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12164, i64 0  ; field
  %t9 = load i32, ptr %t8  ; .First
  %t10 = add i32 0, 0
  %t11 = icmp ne i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L474, label %L475  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L474:
  ; [sparrow-metrics.adb:269:10]
  ; FOR Offset IN  ... LOOP
  ; -- storage for loop parameter Offset
  ; -- compute range bounds
  %t14 = add i32 0, 0
  %t18 = getelementptr i8, ptr %this_s12164, i64 4  ; field
  %t19 = load i32, ptr %t18  ; .Family
  %index.below.first = icmp slt i32 %t19, 1
  %index.above.last = icmp sgt i32 %t19, 256
  %t22 = or i1 %index.below.first, %index.above.last
  br i1 %t22, label %L476, label %L477, !prof !0
L476:
  br label %L478
L478:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; index check failed
  unreachable
L477:
  %t24 = zext i32 %t19 to i64
  %elt.offset = sub nsw i64 %t24, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [49 x i8], ptr @sparrow__metrics__families, i64 %elt.offset  ; &A (I) (composite component)
  %t27 = getelementptr i8, ptr %a.elt.addr, i64 33  ; field
  %t28 = load {ptr, ptr}, ptr %t27  ; .Bounds
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %t30 = icmp eq ptr %a.data, null
  br i1 %t30, label %L479, label %L480, !prof !0
L479:
  br label %L478  ; access-to-object attribute prefix is null
L480:
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t36 = sext i32 %a1.first to i64
  %t37 = sext i32 %a1.last to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t44 = sext i32 -2147483648 to i64
  %t45 = sext i32 2147483647 to i64
  %t46 = icmp sge i64 %t41, %t44
  %t47 = icmp sle i64 %t41, %t45
  %t48 = and i1 %t46, %t47
  br i1 %t48, label %L482, label %L481, !prof !1
L481:
  br label %L478  ; bound check
L482:
  %t49 = trunc i64 %t41 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Offset.range.null = icmp sgt i32 %t14, %t49
  br i1 %Offset.range.null, label %L486, label %L483, !prof !5  ; -> loop.exit / loop.init
L483:
  store i32 %t14, ptr %offset_s12166
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L484
L484:
  %t52 = load i32, ptr %offset_s12166
  ; [sparrow-metrics.adb:270:13]
  ; ASSIGN Total :=
  %t53 = load i64, ptr %total_s12165
  ; apply Long (type conversion)
  ; apply Cells (symbol)
  %t56 = getelementptr i8, ptr %this_s12164, i64 0  ; field
  %t57 = load i32, ptr %t56  ; .First
  %t58 = load i32, ptr %offset_s12166
  %t60 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t57, i32 %t58)
  %t61 = extractvalue {i32, i1} %t60, 0
  %t62 = extractvalue {i32, i1} %t60, 1
  br i1 %t62, label %L487, label %L488, !prof !0
L487:
  br label %L478  ; arithmetic overflow
L488:
  %index.below.first.63 = icmp slt i32 %t61, 1
  %index.above.last.64 = icmp sgt i32 %t61, 32768
  %t65 = or i1 %index.below.first.63, %index.above.last.64
  br i1 %t65, label %L489, label %L490, !prof !0
L489:
  br label %L478  ; index check failed
L490:
  %t66 = zext i32 %t61 to i64
  %elt.offset.67 = sub nsw i64 %t66, 1  ; index - A'FIRST
  %a.elt.addr.68 = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset.67  ; &A (I)
  %a.elt = load i64, ptr %a.elt.addr.68  ; A (I)
  ; bound check omitted: the operands confine the value to Long
  %t71 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t53, i64 %a.elt)
  %t72 = extractvalue {i64, i1} %t71, 0
  %t73 = extractvalue {i64, i1} %t71, 1
  br i1 %t73, label %L491, label %L492, !prof !0
L491:
  br label %L478  ; arithmetic overflow
L492:
  store i64 %t72, ptr %total_s12165  ; assignment
  br label %L485
L485:
  %Offset.at.last = icmp eq i32 %t52, %t49
  br i1 %Offset.at.last, label %L486, label %L493  ; -> loop.exit / loop.inc
L493:
  %t76 = add nsw i32 %t52, 1
  store i32 %t76, ptr %offset_s12166
  br label %L484
L486:
  br label %L473
L475:
  br label %L473
  ; -- END IF
L473:
  ; [sparrow-metrics.adb:273:7]
  ; RETURN from Count
  %t77 = load i64, ptr %total_s12165
  ; bound check omitted: the operands confine the value to Long
  ret i64 %t77
}


; ============================================================
; FUNCTION Whole_Image
  ; [sparrow-metrics.adb:279:4]
; ============================================================
define {ptr, ptr} @sparrow__metrics__whole_image_s3903280918(i64 %p0) {
entry:
  %value_s12168 = alloca i64
  %text_s12169 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L495, label %L494, !prof !1  ; stack extent probe
L494:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L495
L495:
  store i64 %p0, ptr %value_s12168
  ; [sparrow-metrics.adb:280:7]
  ; CONST Text : {ptr, ptr}
  ; apply To_Str (function)
  %t6 = load i64, ptr %value_s12168
  %t7 = call {ptr, ptr} @__ada_integer_image(i64 %t6)  ; 'IMAGE
  %t8 = call {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t7)
  store {ptr, ptr} %t8, ptr %text_s12169  ; the object IS the result
  ; [sparrow-metrics.adb:282:7]
  ; RETURN from Whole_Image
  ; [sparrow-metrics.adb:282:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Text (symbol)
  %t9 = load {ptr, ptr}, ptr %text_s12169
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = load {ptr, ptr}, ptr %text_s12169
  %a.bounds.18 = extractvalue {ptr, ptr} %t17, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a.last = sext i32 %a1.first.20 to i64
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t22  ; index - first
  %t25 = sub i64 %t23, %t22
  %t26 = add i64 %t25, 1
  %t27 = icmp slt i64 %t26, 1
  %index.room = select i1 %t27, i64 0, i64 %t26  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L497, label %L498, !prof !0
L497:
  br label %L499
L499:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; index check failed
  unreachable
L498:
  %t31 = sext i32 %a1.first.20 to i64
  %t32 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t31, %t32  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t36 = add i8 0, 32
  %t37 = icmp eq i8 %a.elt, %t36
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L500, label %L501  ; IF expression condition
L500:
  ; apply Text (symbol)
  %t40 = load {ptr, ptr}, ptr %text_s12169
  %a.data.41 = extractvalue {ptr, ptr} %t40, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %t48 = load {ptr, ptr}, ptr %text_s12169
  %a.bounds.49 = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %t52 = add i32 0, 1
  %t54 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.51, i32 %t52)
  %t55 = extractvalue {i32, i1} %t54, 0
  %t56 = extractvalue {i32, i1} %t54, 1
  br i1 %t56, label %L502, label %L503, !prof !0
L502:
  br label %L499  ; arithmetic overflow
L503:
  %t58 = load {ptr, ptr}, ptr %text_s12169
  %a.bounds.59 = extractvalue {ptr, ptr} %t58, 1
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  %t62 = icmp slt i32 %t55, %a1.first.44
  %t63 = icmp sgt i32 %t55, %a1.last.46
  %t64 = or i1 %t62, %t63
  %t65 = icmp slt i32 %a1.last.61, %a1.first.44
  %t66 = or i1 %t64, %t65
  %t67 = icmp sgt i32 %a1.last.61, %a1.last.46
  %t68 = or i1 %t66, %t67
  %t69 = icmp sle i32 %t55, %a1.last.61
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L504, label %L505, !prof !0
L504:
  br label %L499  ; slice bound outside array
L505:
  %t71 = sub i32 %t55, %a1.first.44
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.41, i32 %t71  ; &A (slice'FIRST)
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t55, ptr %a1.first.addr.74
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.61, ptr %a1.last.addr.75
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  br label %L506
L506:
  br label %L496
L501:
  %t78 = load {ptr, ptr}, ptr %text_s12169
  br label %L507
L507:
  br label %L496
L496:
  %t79 = phi {ptr, ptr} [ %fat, %L506 ], [ %t78, %L507 ]
  %a.data.80 = extractvalue {ptr, ptr} %t79, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t86 = sext i32 %a1.first.83 to i64
  %t87 = sext i32 %a1.last.85 to i64
  %t88 = sub i64 %t87, %t86
  %t89 = add i64 %t88, 1
  %t90 = icmp sgt i64 %t86, %t87
  %t91 = select i1 %t90, i64 0, i64 %t89
  %t92 = mul i64 %t91, 1
  %a.block.bytes = add i64 %t92, 8  ; bounds and elements together
  %a.bounds.94 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.95 = getelementptr i8, ptr %a.bounds.94, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.94, ptr %a.bounds.81, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.95, ptr %a.data.80, i64 %t92, i1 false)
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %a.data.95, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.94, 1
  ret {ptr, ptr} %fat.97
}


; ============================================================
; FUNCTION Decimal_Image
  ; [sparrow-metrics.adb:286:4]
; ============================================================
define {ptr, ptr} @sparrow__metrics__decimal_image_s3903280918(i64 %p0) {
entry:
  %millionths_s12171 = alloca i64
  %size_s12172 = alloca i64
  %fraction_s12173 = alloca {ptr, ptr}
  %last_s12174 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L509, label %L508, !prof !1  ; stack extent probe
L508:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L509
L509:
  store i64 %p0, ptr %millionths_s12171
  ; [sparrow-metrics.adb:287:7]
  ; CONST Size : i64
  %t5 = load i64, ptr %millionths_s12171
  %t8 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t5)
  %t9 = extractvalue {i64, i1} %t8, 0
  %t10 = extractvalue {i64, i1} %t8, 1
  br i1 %t10, label %L510, label %L511, !prof !0
L510:
  br label %L512
L512:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; arithmetic overflow
  unreachable
L511:
  %t12 = icmp slt i64 %t5, 0
  %t6 = select i1 %t12, i64 %t9, i64 %t5
  store i64 %t6, ptr %size_s12172
  ; [sparrow-metrics.adb:288:7]
  ; CONST Fraction : {ptr, ptr}
  ; apply Whole_Image (function)
  %t13 = add i32 0, 1000000
  %t14 = load i64, ptr %size_s12172
  %t15 = add i32 0, 1000000
  %t17 = sext i32 %t15 to i64
  %t18 = ashr i64 %t14, 63  ; all ones when the dividend is negative
  %t19 = xor i64 %t14, %t18  ; reflect a negative dividend
  %t20 = udiv i64 %t19, 1000000
  %t21 = xor i64 %t20, %t18  ; floor quotient
  %t22 = mul i64 %t21, 1000000
  %t16 = sub i64 %t14, %t22
  %t24 = sext i32 %t13 to i64
  %t25 = add nsw i64 %t24, %t16  ; wrapping here is erroneous or impossible
  %t26 = call {ptr, ptr} @sparrow__metrics__whole_image_s3903280918(i64 %t25)
  store {ptr, ptr} %t26, ptr %fraction_s12173  ; the object IS the result
  ; [sparrow-metrics.adb:289:7]
  ; VAR Last : i32
  %t28 = load {ptr, ptr}, ptr %fraction_s12173
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %last_s12174
  ; [sparrow-metrics.adb:291:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L513
  ; -- loop header (L513)
L513:
  ; -- WHILE condition
  %t33 = load i32, ptr %last_s12174, !range !9
  %t35 = load {ptr, ptr}, ptr %fraction_s12173
  %a.bounds.36 = extractvalue {ptr, ptr} %t35, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t39 = icmp sgt i32 %t33, %a1.first
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br label %Landthen_check518
Landthen_check518:
  br i1 %t41, label %Landthen_right516, label %Landthen_done517
Landthen_right516:
  ; apply Fraction (symbol)
  %t42 = load {ptr, ptr}, ptr %fraction_s12173
  %a.data = extractvalue {ptr, ptr} %t42, 0
  %a.bounds.44 = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 0
  %a1.first.46 = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  %t49 = load i32, ptr %last_s12174, !range !9
  %a.last = sext i32 %t49 to i64
  %t51 = sext i32 %a1.first.46 to i64
  %t52 = sext i32 %a1.last.48 to i64
  %index.offset = sub i64 %a.last, %t51  ; index - first
  %t54 = sub i64 %t52, %t51
  %t55 = add i64 %t54, 1
  %t56 = icmp slt i64 %t55, 1
  %index.room = select i1 %t56, i64 0, i64 %t55  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L519, label %L520, !prof !0
L519:
  br label %L512  ; index check failed
L520:
  %t59 = sext i32 %t49 to i64
  %t60 = sext i32 %a1.first.46 to i64
  %elt.offset = sub nsw i64 %t59, %t60  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t64 = add i8 0, 48
  %t65 = icmp eq i8 %a.elt, %t64
  %t66 = zext i1 %t65 to i8
  %t67 = icmp ne i8 %t66, 0
  br label %Landthen_merge521
Landthen_merge521:
  br label %Landthen_done517
Landthen_done517:
  %t68 = phi i1 [ false, %Landthen_check518 ], [ %t67, %Landthen_merge521 ]
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L514, label %L515  ; WHILE cond -> body/exit
  ; -- loop body (L514)
L514:
  ; [sparrow-metrics.adb:292:10]
  ; ASSIGN Last :=
  %t71 = load i32, ptr %last_s12174, !range !9
  %t72 = add i32 0, 1
  %t74 = sub nsw i32 %t71, %t72  ; wrapping here is erroneous or impossible
  %t78 = icmp sge i32 %t74, 0
  %t79 = icmp sle i32 %t74, 2147483647
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L523, label %L522, !prof !1
L522:
  br label %L512  ; bound check
L523:
  store i32 %t74, ptr %last_s12174  ; assignment
  ; -- back to loop header
  br label %L513
  ; -- END LOOP (L515)
L515:
  ; [sparrow-metrics.adb:294:7]
  ; RETURN from Decimal_Image
  ; [sparrow-metrics.adb:294:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t81 = load i64, ptr %millionths_s12171
  %t82 = add i32 0, 0
  %t84 = sext i32 %t82 to i64
  %t83 = icmp slt i64 %t81, %t84
  %t85 = zext i1 %t83 to i8
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L525, label %L526  ; IF expression condition
L525:
  %t87 = getelementptr [1 x i8], ptr @.str17, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t87, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd19, 1
  br label %L527
L527:
  br label %L524
L526:
  %t90 = getelementptr [0 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.91 = insertvalue {ptr, ptr} undef, ptr %t90, 0
  %fat.92 = insertvalue {ptr, ptr} %fat.data.91, ptr @.bnd20, 1
  br label %L528
L528:
  br label %L524
L524:
  %t93 = phi {ptr, ptr} [ %fat, %L527 ], [ %fat.92, %L528 ]
  ; apply Whole_Image (function)
  %t94 = load i64, ptr %size_s12172
  %t95 = add i32 0, 1000000
  %t97 = sext i32 %t95 to i64
  %t96 = sdiv i64 %t94, %t97
  %t98 = call {ptr, ptr} @sparrow__metrics__whole_image_s3903280918(i64 %t96)
  ; [sparrow-metrics.adb:295:17]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t99 = load i32, ptr %last_s12174, !range !9
  %t101 = load {ptr, ptr}, ptr %fraction_s12173
  %a.bounds.102 = extractvalue {ptr, ptr} %t101, 1
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %t105 = icmp eq i32 %t99, %a1.first.104
  %t106 = zext i1 %t105 to i8
  %t107 = icmp ne i8 %t106, 0
  br i1 %t107, label %L530, label %L531  ; IF expression condition
L530:
  %t108 = getelementptr [0 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.109 = insertvalue {ptr, ptr} undef, ptr %t108, 0
  %fat.110 = insertvalue {ptr, ptr} %fat.data.109, ptr @.bnd21, 1
  br label %L532
L532:
  br label %L529
L531:
  %t111 = getelementptr [1 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %t111, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr @.bnd22, 1
  ; apply Fraction (symbol)
  %t114 = load {ptr, ptr}, ptr %fraction_s12173
  %a.data.115 = extractvalue {ptr, ptr} %t114, 0
  %a.bounds.116 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  %t122 = load {ptr, ptr}, ptr %fraction_s12173
  %a.bounds.123 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  %t126 = add i32 0, 1
  %t128 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.125, i32 %t126)
  %t129 = extractvalue {i32, i1} %t128, 0
  %t130 = extractvalue {i32, i1} %t128, 1
  br i1 %t130, label %L533, label %L534, !prof !0
L533:
  br label %L512  ; arithmetic overflow
L534:
  %t131 = load i32, ptr %last_s12174, !range !9
  %t132 = icmp slt i32 %t129, %a1.first.118
  %t133 = icmp sgt i32 %t129, %a1.last.120
  %t134 = or i1 %t132, %t133
  %t135 = icmp slt i32 %t131, %a1.first.118
  %t136 = or i1 %t134, %t135
  %t137 = icmp sgt i32 %t131, %a1.last.120
  %t138 = or i1 %t136, %t137
  %t139 = icmp sle i32 %t129, %t131
  %t140 = and i1 %t138, %t139
  br i1 %t140, label %L535, label %L536, !prof !0
L535:
  br label %L512  ; slice bound outside array
L536:
  %t141 = sub i32 %t129, %a1.first.118
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.115, i32 %t141  ; &A (slice'FIRST)
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t129, ptr %a1.first.addr.144
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t131, ptr %a1.last.addr.145
  %fat.data.146 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.147 = insertvalue {ptr, ptr} %fat.data.146, ptr %a.bounds.slot, 1
  %a.bounds.148 = extractvalue {ptr, ptr} %fat.113, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.150 = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.152 = load i32, ptr %a1.last.addr.151
  %a.data.153 = extractvalue {ptr, ptr} %fat.113, 0
  %a.bounds.154 = extractvalue {ptr, ptr} %fat.147, 1
  %a1.first.addr.155 = getelementptr inbounds i32, ptr %a.bounds.154, i32 0
  %a1.first.156 = load i32, ptr %a1.first.addr.155
  %a1.last.addr.157 = getelementptr inbounds i32, ptr %a.bounds.154, i32 1
  %a1.last.158 = load i32, ptr %a1.last.addr.157
  %a.data.159 = extractvalue {ptr, ptr} %fat.147, 0
  %t160 = sext i32 %a1.first.150 to i64
  %t161 = sext i32 %a1.last.152 to i64
  %t162 = sub i64 %t161, %t160
  %t163 = add i64 %t162, 1
  %t164 = icmp sgt i64 %t160, %t161
  %t165 = select i1 %t164, i64 0, i64 %t163
  %t166 = sext i32 %a1.first.156 to i64
  %t167 = sext i32 %a1.last.158 to i64
  %t168 = sub i64 %t167, %t166
  %t169 = add i64 %t168, 1
  %t170 = icmp sgt i64 %t166, %t167
  %t171 = select i1 %t170, i64 0, i64 %t169
  %t172 = add i64 %t165, %t171
  %t173 = icmp eq i64 %t165, 0
  %t174 = select i1 %t173, i32 %a1.first.156, i32 %a1.first.150  ; result low (null-left → right's low)
  %t175 = sext i32 %t174 to i64
  %t176 = add i64 %t175, %t172
  %t177 = sub i64 %t176, 1  ; low + total_len - 1
  %t178 = sext i32 %a1.last.158 to i64
  %t179 = select i1 %t173, i64 %t178, i64 %t177  ; result high (null-left → right's high)
  %t180 = icmp ne i64 %t172, 0
  %t182 = sext i32 2147483647 to i64
  %t183 = icmp sgt i64 %t179, %t182
  %t184 = and i1 %t183, %t180  ; upper-bound check (non-null result)
  br i1 %t184, label %L537, label %L538, !prof !0
L537:
  br label %L512  ; catenation result upper bound exceeds index subtype
L538:
  %a.block.bytes = add i64 %t172, 8  ; bounds and elements together
  %a.bounds.186 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.187 = getelementptr i8, ptr %a.bounds.186, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.187, ptr %a.data.153, i64 %t165, i1 false)
  %t188 = getelementptr i8, ptr %a.data.187, i64 %t165
  call void @llvm.memcpy.p0.p0.i64(ptr %t188, ptr %a.data.159, i64 %t171, i1 false)
  %t189 = trunc i64 %t179 to i32
  %a1.first.addr.190 = getelementptr inbounds i32, ptr %a.bounds.186, i32 0
  store i32 %t174, ptr %a1.first.addr.190
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.186, i32 1
  store i32 %t189, ptr %a1.last.addr.191
  %fat.data.192 = insertvalue {ptr, ptr} undef, ptr %a.data.187, 0
  %fat.193 = insertvalue {ptr, ptr} %fat.data.192, ptr %a.bounds.186, 1
  br label %L539
L539:
  br label %L529
L529:
  %t194 = phi {ptr, ptr} [ %fat.110, %L532 ], [ %fat.193, %L539 ]
  %a.bounds.195 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.196 = getelementptr inbounds i32, ptr %a.bounds.195, i32 0
  %a1.first.197 = load i32, ptr %a1.first.addr.196
  %a1.last.addr.198 = getelementptr inbounds i32, ptr %a.bounds.195, i32 1
  %a1.last.199 = load i32, ptr %a1.last.addr.198
  %a.data.200 = extractvalue {ptr, ptr} %t93, 0
  %a.bounds.201 = extractvalue {ptr, ptr} %t98, 1
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.201, i32 0
  %a1.first.203 = load i32, ptr %a1.first.addr.202
  %a1.last.addr.204 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  %a1.last.205 = load i32, ptr %a1.last.addr.204
  %a.data.206 = extractvalue {ptr, ptr} %t98, 0
  %a.bounds.207 = extractvalue {ptr, ptr} %t194, 1
  %a1.first.addr.208 = getelementptr inbounds i32, ptr %a.bounds.207, i32 0
  %a1.first.209 = load i32, ptr %a1.first.addr.208
  %a1.last.addr.210 = getelementptr inbounds i32, ptr %a.bounds.207, i32 1
  %a1.last.211 = load i32, ptr %a1.last.addr.210
  %a.data.212 = extractvalue {ptr, ptr} %t194, 0
  %t213 = sext i32 %a1.first.197 to i64
  %t214 = sext i32 %a1.last.199 to i64
  %t215 = sub i64 %t214, %t213
  %t216 = add i64 %t215, 1
  %t217 = icmp sgt i64 %t213, %t214
  %t218 = select i1 %t217, i64 0, i64 %t216
  %t219 = sext i32 %a1.first.203 to i64
  %t220 = sext i32 %a1.last.205 to i64
  %t221 = sub i64 %t220, %t219
  %t222 = add i64 %t221, 1
  %t223 = icmp sgt i64 %t219, %t220
  %t224 = select i1 %t223, i64 0, i64 %t222
  %t225 = add i64 %t218, %t224
  %t226 = sext i32 %a1.first.209 to i64
  %t227 = sext i32 %a1.last.211 to i64
  %t228 = sub i64 %t227, %t226
  %t229 = add i64 %t228, 1
  %t230 = icmp sgt i64 %t226, %t227
  %t231 = select i1 %t230, i64 0, i64 %t229
  %t232 = add i64 %t225, %t231
  %t233 = icmp eq i64 %t218, 0
  %t234 = select i1 %t233, i32 %a1.first.203, i32 %a1.first.197  ; result low (null-left → right's low)
  %t235 = icmp eq i64 %t225, 0
  %t236 = select i1 %t235, i32 %a1.first.209, i32 %t234  ; result low (null-left → right's low)
  %t237 = sext i32 %t236 to i64
  %t238 = add i64 %t237, %t232
  %t239 = sub i64 %t238, 1  ; low + total_len - 1
  %t240 = sext i32 %a1.last.211 to i64
  %t241 = select i1 %t235, i64 %t240, i64 %t239  ; result high (null-left → right's high)
  %t242 = icmp ne i64 %t232, 0
  %t244 = sext i32 2147483647 to i64
  %t245 = icmp sgt i64 %t241, %t244
  %t246 = and i1 %t245, %t242  ; upper-bound check (non-null result)
  br i1 %t246, label %L540, label %L541, !prof !0
L540:
  br label %L512  ; catenation result upper bound exceeds index subtype
L541:
  %a.block.bytes.247 = add i64 %t232, 8  ; bounds and elements together
  %a.bounds.248 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.247)
  %a.data.249 = getelementptr i8, ptr %a.bounds.248, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.249, ptr %a.data.200, i64 %t218, i1 false)
  %t250 = getelementptr i8, ptr %a.data.249, i64 %t218
  call void @llvm.memcpy.p0.p0.i64(ptr %t250, ptr %a.data.206, i64 %t224, i1 false)
  %t251 = add i64 %t218, %t224  ; past operand 2
  %t252 = getelementptr i8, ptr %a.data.249, i64 %t251
  call void @llvm.memcpy.p0.p0.i64(ptr %t252, ptr %a.data.212, i64 %t231, i1 false)
  %t253 = trunc i64 %t241 to i32
  %a1.first.addr.254 = getelementptr inbounds i32, ptr %a.bounds.248, i32 0
  store i32 %t236, ptr %a1.first.addr.254
  %a1.last.addr.255 = getelementptr inbounds i32, ptr %a.bounds.248, i32 1
  store i32 %t253, ptr %a1.last.addr.255
  %fat.data.256 = insertvalue {ptr, ptr} undef, ptr %a.data.249, 0
  %fat.257 = insertvalue {ptr, ptr} %fat.data.256, ptr %a.bounds.248, 1
  ret {ptr, ptr} %fat.257
}


; ============================================================
; FUNCTION Bound_Image
  ; [sparrow-metrics.adb:298:4]
; ============================================================
define {ptr, ptr} @sparrow__metrics__bound_image_s3926257781(double %p0) inlinehint {
entry:
  %bound_s12176 = alloca double
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L543, label %L542, !prof !1  ; stack extent probe
L542:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L543
L543:
  store double %p0, ptr %bound_s12176
  ; [sparrow-metrics.adb:299:21]
  ; RETURN from Bound_Image
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t7 = fsub double 0.0, 0x42A05EF39B200000
  %t10 = load double, ptr %bound_s12176
  %t11 = fcmp olt double 0x42A05EF39B200000, %t10
  %t8 = select i1 %t11, double 0x42A05EF39B200000, double %t10  ; 'MIN
  %t12 = fcmp ogt double %t7, %t8
  %t5 = select i1 %t12, double %t7, double %t8  ; 'MAX
  %t14 = fmul double %t5, 0x412E848000000000
  %t15 = call double @llvm.round.f64(double %t14)
  %t16 = fcmp oge double %t15, 0xC3E0000000000000
  %t17 = fcmp olt double %t15, 0x43E0000000000000
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L545, label %L544, !prof !1
L544:
  br label %L546
L546:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; real value outside the integer target's representation
  unreachable
L545:
  %t20 = fptosi double %t15 to i64
  %t21 = call {ptr, ptr} @sparrow__metrics__decimal_image_s3903280918(i64 %t20)
  %a.data = extractvalue {ptr, ptr} %t21, 0
  %a.bounds = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t28 = sext i32 %a1.first to i64
  %t29 = sext i32 %a1.last to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = mul i64 %t33, 1
  %a.block.bytes = add i64 %t34, 8  ; bounds and elements together
  %a.bounds.36 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.37 = getelementptr i8, ptr %a.bounds.36, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.36, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.37, ptr %a.data, i64 %t34, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.37, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.36, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; PROCEDURE Write_Text
  ; [sparrow-metrics.adb:301:4]
; ============================================================
define void @sparrow__metrics__write_text_s2642611327(ptr nonnull noalias dereferenceable(21) %p0) {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %ss.mark = alloca { ptr, i64, i64 }
  %names_s12178 = alloca i32
  %total_s12179 = alloca i32
  %index_s12183 = alloca i32  ; loop parameter
  %ss.mark.14 = alloca { ptr, i64, i64 }
  %ss.mark.16 = alloca { ptr, i64, i64 }
  %item__renamed_addr_s12184 = alloca ptr  ; renamed address slot
  %name__renamed_addr_s12186 = alloca ptr  ; renamed address slot
  %t33 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %t76 = alloca i8
  %t199 = alloca i8
  %entry_index_s12188 = alloca i32  ; loop parameter
  %ss.mark.280 = alloca { ptr, i64, i64 }
  %ss.mark.282 = alloca { ptr, i64, i64 }
  %entry_item__renamed_addr_s12189 = alloca ptr  ; renamed address slot
  %set__renamed_addr_s12191 = alloca ptr  ; renamed address slot
  %t298 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %t362 = alloca i8
  %ss.mark.438 = alloca { ptr, i64, i64 }
  %bounds__renamed_addr_s12193 = alloca ptr  ; renamed address slot
  %t446 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %cumulative_s12195 = alloca i64
  %offset_s12196 = alloca i32  ; loop parameter
  %ss.mark.475 = alloca { ptr, i64, i64 }
  %t670 = alloca i8
  %t844 = alloca i8
  %t979 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L548, label %L547, !prof !1  ; stack extent probe
L547:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L548
L548:
  ; Frame for nested function access
  %into_s12177 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-metrics.adb:302:7]
  ; CONST Names : i32
  %t7 = load atomic volatile i32, ptr @sparrow__metrics__family_total seq_cst, align 4
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %names_s12178
  ; [sparrow-metrics.adb:303:7]
  ; CONST Total : i32
  %t8 = load atomic volatile i32, ptr @sparrow__metrics__series_total seq_cst, align 4
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t8, ptr %total_s12179
  store i1 true, ptr @braced_s12180.elab  ; Braced body elaborated
  ; [sparrow-metrics.adb:311:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t9 = add i32 0, 1
  %t10 = load i32, ptr %names_s12178, !range !9
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t9, %t10
  br i1 %Index.range.null, label %L552, label %L549, !prof !5  ; -> loop.exit / loop.init
L549:
  store i32 %t9, ptr %index_s12183
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L550
L550:
  %t13 = load i32, ptr %index_s12183
  %ss.mark.entry.15 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.15, ptr %ss.mark.14
  ; [sparrow-metrics.adb:312:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.17 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.17, ptr %ss.mark.16
  %t19 = load i32, ptr %index_s12183, !range !9
  %index.below.first = icmp slt i32 %t19, 1
  %index.above.last = icmp sgt i32 %t19, 256
  %t22 = or i1 %index.below.first, %index.above.last
  br i1 %t22, label %L553, label %L554, !prof !0
L553:
  br label %L555
L555:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; index check failed
  unreachable
L554:
  %t24 = zext i32 %t19 to i64
  %elt.offset = sub nsw i64 %t24, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [49 x i8], ptr @sparrow__metrics__families, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12184
  %t27 = load ptr, ptr %item__renamed_addr_s12184  ; renamed address
  %t28 = getelementptr i8, ptr %t27, i64 0  ; field
  %t29 = load {ptr, ptr}, ptr %t28  ; .Name
  %a.data = extractvalue {ptr, ptr} %t29, 0
  %t32 = icmp eq ptr %a.data, null
  br i1 %t32, label %L556, label %L557, !prof !0
L556:
  br label %L555  ; access check (null dereference)
L557:
  store {ptr, ptr} %t29, ptr %t33
  store ptr %t33, ptr %name__renamed_addr_s12186
  ; [sparrow-metrics.adb:316:13]
  ; CALL Append
  ; apply Append (procedure)
  %t35 = getelementptr [7 x i8], ptr @.str21, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd23, 1
  %t38 = load ptr, ptr %name__renamed_addr_s12186  ; renamed address
  %fat.39 = load {ptr, ptr}, ptr %t38
  %t40 = getelementptr [1 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.41 = insertvalue {ptr, ptr} undef, ptr %t40, 0
  %fat.42 = insertvalue {ptr, ptr} %fat.data.41, ptr @.bnd24, 1
  ; apply Escaped (function)
  %t43 = load ptr, ptr %item__renamed_addr_s12184  ; renamed address
  %t44 = getelementptr i8, ptr %t43, i64 16  ; field
  %t45 = load {ptr, ptr}, ptr %t44  ; .Help
  %a.data.47 = extractvalue {ptr, ptr} %t45, 0
  %t48 = icmp eq ptr %a.data.47, null
  br i1 %t48, label %L558, label %L559, !prof !0
L558:
  br label %L555  ; access check (null dereference)
L559:
  %t50 = call {ptr, ptr} @sparrow__metrics__escaped_s2889411810({ptr, ptr} %t45, i8 0)
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data.57 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %fat.39, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %a.data.63 = extractvalue {ptr, ptr} %fat.39, 0
  %a.bounds.64 = extractvalue {ptr, ptr} %fat.42, 1
  %a1.first.addr.65 = getelementptr inbounds i32, ptr %a.bounds.64, i32 0
  %a1.first.66 = load i32, ptr %a1.first.addr.65
  %a1.last.addr.67 = getelementptr inbounds i32, ptr %a.bounds.64, i32 1
  %a1.last.68 = load i32, ptr %a1.last.addr.67
  %a.data.69 = extractvalue {ptr, ptr} %fat.42, 0
  %a.bounds.70 = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %a.data.75 = extractvalue {ptr, ptr} %t50, 0
  store i8 10, ptr %t76
  %fat.data.77 = insertvalue {ptr, ptr} undef, ptr %t76, 0
  %fat.78 = insertvalue {ptr, ptr} %fat.data.77, ptr @.bnd25, 1
  %a.bounds.79 = extractvalue {ptr, ptr} %fat.78, 1
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.81 = load i32, ptr %a1.first.addr.80
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.83 = load i32, ptr %a1.last.addr.82
  %a.data.84 = extractvalue {ptr, ptr} %fat.78, 0
  %t85 = sext i32 %a1.first to i64
  %t86 = sext i32 %a1.last to i64
  %t87 = sub i64 %t86, %t85
  %t88 = add i64 %t87, 1
  %t89 = icmp sgt i64 %t85, %t86
  %t90 = select i1 %t89, i64 0, i64 %t88
  %t91 = sext i32 %a1.first.60 to i64
  %t92 = sext i32 %a1.last.62 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t97 = add i64 %t90, %t96
  %t98 = sext i32 %a1.first.66 to i64
  %t99 = sext i32 %a1.last.68 to i64
  %t100 = sub i64 %t99, %t98
  %t101 = add i64 %t100, 1
  %t102 = icmp sgt i64 %t98, %t99
  %t103 = select i1 %t102, i64 0, i64 %t101
  %t104 = add i64 %t97, %t103
  %t105 = sext i32 %a1.first.72 to i64
  %t106 = sext i32 %a1.last.74 to i64
  %t107 = sub i64 %t106, %t105
  %t108 = add i64 %t107, 1
  %t109 = icmp sgt i64 %t105, %t106
  %t110 = select i1 %t109, i64 0, i64 %t108
  %t111 = add i64 %t104, %t110
  %t112 = sext i32 %a1.first.81 to i64
  %t113 = sext i32 %a1.last.83 to i64
  %t114 = sub i64 %t113, %t112
  %t115 = add i64 %t114, 1
  %t116 = icmp sgt i64 %t112, %t113
  %t117 = select i1 %t116, i64 0, i64 %t115
  %t118 = add i64 %t111, %t117
  %t119 = icmp eq i64 %t90, 0
  %t120 = select i1 %t119, i32 %a1.first.60, i32 %a1.first  ; result low (null-left → right's low)
  %t121 = icmp eq i64 %t97, 0
  %t122 = select i1 %t121, i32 %a1.first.66, i32 %t120  ; result low (null-left → right's low)
  %t123 = icmp eq i64 %t104, 0
  %t124 = select i1 %t123, i32 %a1.first.72, i32 %t122  ; result low (null-left → right's low)
  %t125 = icmp eq i64 %t111, 0
  %t126 = select i1 %t125, i32 %a1.first.81, i32 %t124  ; result low (null-left → right's low)
  %t127 = sext i32 %t126 to i64
  %t128 = add i64 %t127, %t118
  %t129 = sub i64 %t128, 1  ; low + total_len - 1
  %t130 = sext i32 %a1.last.83 to i64
  %t131 = select i1 %t125, i64 %t130, i64 %t129  ; result high (null-left → right's high)
  %t132 = icmp ne i64 %t118, 0
  %t134 = sext i32 2147483647 to i64
  %t135 = icmp sgt i64 %t131, %t134
  %t136 = and i1 %t135, %t132  ; upper-bound check (non-null result)
  br i1 %t136, label %L560, label %L561, !prof !0
L560:
  br label %L555  ; catenation result upper bound exceeds index subtype
L561:
  %a.block.bytes = add i64 %t118, 8  ; bounds and elements together
  %a.bounds.138 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.139 = getelementptr i8, ptr %a.bounds.138, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.139, ptr %a.data.57, i64 %t90, i1 false)
  %t140 = getelementptr i8, ptr %a.data.139, i64 %t90
  call void @llvm.memcpy.p0.p0.i64(ptr %t140, ptr %a.data.63, i64 %t96, i1 false)
  %t141 = add i64 %t90, %t96  ; past operand 2
  %t142 = getelementptr i8, ptr %a.data.139, i64 %t141
  call void @llvm.memcpy.p0.p0.i64(ptr %t142, ptr %a.data.69, i64 %t103, i1 false)
  %t143 = add i64 %t141, %t103  ; past operand 3
  %t144 = getelementptr i8, ptr %a.data.139, i64 %t143
  call void @llvm.memcpy.p0.p0.i64(ptr %t144, ptr %a.data.75, i64 %t110, i1 false)
  %t145 = add i64 %t143, %t110  ; past operand 4
  %t146 = getelementptr i8, ptr %a.data.139, i64 %t145
  call void @llvm.memcpy.p0.p0.i64(ptr %t146, ptr %a.data.84, i64 %t117, i1 false)
  %t147 = trunc i64 %t131 to i32
  %a1.first.addr.148 = getelementptr inbounds i32, ptr %a.bounds.138, i32 0
  store i32 %t126, ptr %a1.first.addr.148
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  store i32 %t147, ptr %a1.last.addr.149
  %fat.data.150 = insertvalue {ptr, ptr} undef, ptr %a.data.139, 0
  %fat.151 = insertvalue {ptr, ptr} %fat.data.150, ptr %a.bounds.138, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12177, {ptr, ptr} %fat.151)
  ; [sparrow-metrics.adb:317:13]
  ; CALL Append
  ; apply Append (procedure)
  %t153 = getelementptr [7 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.154 = insertvalue {ptr, ptr} undef, ptr %t153, 0
  %fat.155 = insertvalue {ptr, ptr} %fat.data.154, ptr @.bnd26, 1
  %t156 = load ptr, ptr %name__renamed_addr_s12186  ; renamed address
  %fat.157 = load {ptr, ptr}, ptr %t156
  %t158 = getelementptr [1 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd27, 1
  ; [sparrow-metrics.adb:318:30]
  ; CASE expression
  ; -- evaluate selecting expression
  %t161 = load ptr, ptr %item__renamed_addr_s12184  ; renamed address
  %t162 = getelementptr i8, ptr %t161, i64 32  ; field
  %t163 = load i8, ptr %t162  ; .Kind
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t163, label %L563 [ i8 0, label %L564 i8 1, label %L565 i8 2, label %L566 ]
  ; -- CASE expression alternatives
L564:
  %t164 = getelementptr [7 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.165 = insertvalue {ptr, ptr} undef, ptr %t164, 0
  %fat.166 = insertvalue {ptr, ptr} %fat.data.165, ptr @.bnd28, 1
  br label %L567
L567:
  br label %L562
L565:
  %t167 = getelementptr [5 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.168 = insertvalue {ptr, ptr} undef, ptr %t167, 0
  %fat.169 = insertvalue {ptr, ptr} %fat.data.168, ptr @.bnd29, 1
  br label %L568
L568:
  br label %L562
L566:
  %t170 = getelementptr [9 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.171 = insertvalue {ptr, ptr} undef, ptr %t170, 0
  %fat.172 = insertvalue {ptr, ptr} %fat.data.171, ptr @.bnd30, 1
  br label %L569
L569:
  br label %L562
L563:
  br label %L555  ; case expression: no alternative covers the selecting expression
L562:
  %t173 = phi {ptr, ptr} [ %fat.166, %L567 ], [ %fat.169, %L568 ], [ %fat.172, %L569 ]
  %a.bounds.175 = extractvalue {ptr, ptr} %fat.155, 1
  %a1.first.addr.176 = getelementptr inbounds i32, ptr %a.bounds.175, i32 0
  %a1.first.177 = load i32, ptr %a1.first.addr.176
  %a1.last.addr.178 = getelementptr inbounds i32, ptr %a.bounds.175, i32 1
  %a1.last.179 = load i32, ptr %a1.last.addr.178
  %a.data.180 = extractvalue {ptr, ptr} %fat.155, 0
  %a.bounds.181 = extractvalue {ptr, ptr} %fat.157, 1
  %a1.first.addr.182 = getelementptr inbounds i32, ptr %a.bounds.181, i32 0
  %a1.first.183 = load i32, ptr %a1.first.addr.182
  %a1.last.addr.184 = getelementptr inbounds i32, ptr %a.bounds.181, i32 1
  %a1.last.185 = load i32, ptr %a1.last.addr.184
  %a.data.186 = extractvalue {ptr, ptr} %fat.157, 0
  %a.bounds.187 = extractvalue {ptr, ptr} %fat.160, 1
  %a1.first.addr.188 = getelementptr inbounds i32, ptr %a.bounds.187, i32 0
  %a1.first.189 = load i32, ptr %a1.first.addr.188
  %a1.last.addr.190 = getelementptr inbounds i32, ptr %a.bounds.187, i32 1
  %a1.last.191 = load i32, ptr %a1.last.addr.190
  %a.data.192 = extractvalue {ptr, ptr} %fat.160, 0
  %a.bounds.193 = extractvalue {ptr, ptr} %t173, 1
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds.193, i32 0
  %a1.first.195 = load i32, ptr %a1.first.addr.194
  %a1.last.addr.196 = getelementptr inbounds i32, ptr %a.bounds.193, i32 1
  %a1.last.197 = load i32, ptr %a1.last.addr.196
  %a.data.198 = extractvalue {ptr, ptr} %t173, 0
  store i8 10, ptr %t199
  %fat.data.200 = insertvalue {ptr, ptr} undef, ptr %t199, 0
  %fat.201 = insertvalue {ptr, ptr} %fat.data.200, ptr @.bnd31, 1
  %a.bounds.202 = extractvalue {ptr, ptr} %fat.201, 1
  %a1.first.addr.203 = getelementptr inbounds i32, ptr %a.bounds.202, i32 0
  %a1.first.204 = load i32, ptr %a1.first.addr.203
  %a1.last.addr.205 = getelementptr inbounds i32, ptr %a.bounds.202, i32 1
  %a1.last.206 = load i32, ptr %a1.last.addr.205
  %a.data.207 = extractvalue {ptr, ptr} %fat.201, 0
  %t208 = sext i32 %a1.first.177 to i64
  %t209 = sext i32 %a1.last.179 to i64
  %t210 = sub i64 %t209, %t208
  %t211 = add i64 %t210, 1
  %t212 = icmp sgt i64 %t208, %t209
  %t213 = select i1 %t212, i64 0, i64 %t211
  %t214 = sext i32 %a1.first.183 to i64
  %t215 = sext i32 %a1.last.185 to i64
  %t216 = sub i64 %t215, %t214
  %t217 = add i64 %t216, 1
  %t218 = icmp sgt i64 %t214, %t215
  %t219 = select i1 %t218, i64 0, i64 %t217
  %t220 = add i64 %t213, %t219
  %t221 = sext i32 %a1.first.189 to i64
  %t222 = sext i32 %a1.last.191 to i64
  %t223 = sub i64 %t222, %t221
  %t224 = add i64 %t223, 1
  %t225 = icmp sgt i64 %t221, %t222
  %t226 = select i1 %t225, i64 0, i64 %t224
  %t227 = add i64 %t220, %t226
  %t228 = sext i32 %a1.first.195 to i64
  %t229 = sext i32 %a1.last.197 to i64
  %t230 = sub i64 %t229, %t228
  %t231 = add i64 %t230, 1
  %t232 = icmp sgt i64 %t228, %t229
  %t233 = select i1 %t232, i64 0, i64 %t231
  %t234 = add i64 %t227, %t233
  %t235 = sext i32 %a1.first.204 to i64
  %t236 = sext i32 %a1.last.206 to i64
  %t237 = sub i64 %t236, %t235
  %t238 = add i64 %t237, 1
  %t239 = icmp sgt i64 %t235, %t236
  %t240 = select i1 %t239, i64 0, i64 %t238
  %t241 = add i64 %t234, %t240
  %t242 = icmp eq i64 %t213, 0
  %t243 = select i1 %t242, i32 %a1.first.183, i32 %a1.first.177  ; result low (null-left → right's low)
  %t244 = icmp eq i64 %t220, 0
  %t245 = select i1 %t244, i32 %a1.first.189, i32 %t243  ; result low (null-left → right's low)
  %t246 = icmp eq i64 %t227, 0
  %t247 = select i1 %t246, i32 %a1.first.195, i32 %t245  ; result low (null-left → right's low)
  %t248 = icmp eq i64 %t234, 0
  %t249 = select i1 %t248, i32 %a1.first.204, i32 %t247  ; result low (null-left → right's low)
  %t250 = sext i32 %t249 to i64
  %t251 = add i64 %t250, %t241
  %t252 = sub i64 %t251, 1  ; low + total_len - 1
  %t253 = sext i32 %a1.last.206 to i64
  %t254 = select i1 %t248, i64 %t253, i64 %t252  ; result high (null-left → right's high)
  %t255 = icmp ne i64 %t241, 0
  %t257 = sext i32 2147483647 to i64
  %t258 = icmp sgt i64 %t254, %t257
  %t259 = and i1 %t258, %t255  ; upper-bound check (non-null result)
  br i1 %t259, label %L570, label %L571, !prof !0
L570:
  br label %L555  ; catenation result upper bound exceeds index subtype
L571:
  %a.block.bytes.260 = add i64 %t241, 8  ; bounds and elements together
  %a.bounds.261 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.260)
  %a.data.262 = getelementptr i8, ptr %a.bounds.261, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.262, ptr %a.data.180, i64 %t213, i1 false)
  %t263 = getelementptr i8, ptr %a.data.262, i64 %t213
  call void @llvm.memcpy.p0.p0.i64(ptr %t263, ptr %a.data.186, i64 %t219, i1 false)
  %t264 = add i64 %t213, %t219  ; past operand 2
  %t265 = getelementptr i8, ptr %a.data.262, i64 %t264
  call void @llvm.memcpy.p0.p0.i64(ptr %t265, ptr %a.data.192, i64 %t226, i1 false)
  %t266 = add i64 %t264, %t226  ; past operand 3
  %t267 = getelementptr i8, ptr %a.data.262, i64 %t266
  call void @llvm.memcpy.p0.p0.i64(ptr %t267, ptr %a.data.198, i64 %t233, i1 false)
  %t268 = add i64 %t266, %t233  ; past operand 4
  %t269 = getelementptr i8, ptr %a.data.262, i64 %t268
  call void @llvm.memcpy.p0.p0.i64(ptr %t269, ptr %a.data.207, i64 %t240, i1 false)
  %t270 = trunc i64 %t254 to i32
  %a1.first.addr.271 = getelementptr inbounds i32, ptr %a.bounds.261, i32 0
  store i32 %t249, ptr %a1.first.addr.271
  %a1.last.addr.272 = getelementptr inbounds i32, ptr %a.bounds.261, i32 1
  store i32 %t270, ptr %a1.last.addr.272
  %fat.data.273 = insertvalue {ptr, ptr} undef, ptr %a.data.262, 0
  %fat.274 = insertvalue {ptr, ptr} %fat.data.273, ptr %a.bounds.261, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12177, {ptr, ptr} %fat.274)
  ; [sparrow-metrics.adb:322:13]
  ; FOR Entry_Index IN  ... LOOP
  ; -- storage for loop parameter Entry_Index
  ; -- compute range bounds
  %t275 = add i32 0, 1
  %t276 = load i32, ptr %total_s12179, !range !9
  ; -- loop.entry: no iteration at all if the range is null
  %Entry_Index.range.null = icmp sgt i32 %t275, %t276
  br i1 %Entry_Index.range.null, label %L575, label %L572, !prof !5  ; -> loop.exit / loop.init
L572:
  store i32 %t275, ptr %entry_index_s12188
  %iteration.mark.278 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L573
L573:
  %t279 = load i32, ptr %entry_index_s12188
  %ss.mark.entry.281 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.281, ptr %ss.mark.280
  ; [sparrow-metrics.adb:323:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.283 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.283, ptr %ss.mark.282
  %t285 = load i32, ptr %entry_index_s12188, !range !9
  %index.below.first.286 = icmp slt i32 %t285, 1
  %index.above.last.287 = icmp sgt i32 %t285, 4096
  %t288 = or i1 %index.below.first.286, %index.above.last.287
  br i1 %t288, label %L576, label %L577, !prof !0
L576:
  br label %L555  ; index check failed
L577:
  %t289 = zext i32 %t285 to i64
  %elt.offset.290 = sub nsw i64 %t289, 1  ; index - A'FIRST
  %a.elt.addr.291 = getelementptr inbounds [24 x i8], ptr @sparrow__metrics__series_table, i64 %elt.offset.290  ; &A (I) (composite component)
  store ptr %a.elt.addr.291, ptr %entry_item__renamed_addr_s12189
  %t292 = load ptr, ptr %entry_item__renamed_addr_s12189  ; renamed address
  %t293 = getelementptr i8, ptr %t292, i64 4  ; field
  %t294 = load {ptr, ptr}, ptr %t293  ; .Set
  %a.data.296 = extractvalue {ptr, ptr} %t294, 0
  %t297 = icmp eq ptr %a.data.296, null
  br i1 %t297, label %L578, label %L579, !prof !0
L578:
  br label %L555  ; access check (null dereference)
L579:
  store {ptr, ptr} %t294, ptr %t298
  store ptr %t298, ptr %set__renamed_addr_s12191
  ; [sparrow-metrics.adb:327:19]
  ; IF statement
  ; -- evaluate condition
  %t299 = load ptr, ptr %entry_item__renamed_addr_s12189  ; renamed address
  %t300 = getelementptr i8, ptr %t299, i64 0  ; field
  %t301 = load i32, ptr %t300  ; .Family
  %t302 = load i32, ptr %index_s12183, !range !9
  %t303 = icmp eq i32 %t301, %t302
  %t304 = zext i1 %t303 to i8
  %t305 = icmp ne i8 %t304, 0
  br i1 %t305, label %L581, label %L582  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L581:
  ; [sparrow-metrics.adb:328:22]
  ; IF statement
  ; -- evaluate condition
  %t306 = load ptr, ptr %item__renamed_addr_s12184  ; renamed address
  %t307 = getelementptr i8, ptr %t306, i64 32  ; field
  %t308 = load i8, ptr %t307  ; .Kind
  %t310 = icmp ne i8 %t308, 2
  %t311 = zext i1 %t310 to i8
  %t312 = icmp ne i8 %t311, 0
  br i1 %t312, label %L584, label %L585  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L584:
  ; [sparrow-metrics.adb:329:25]
  ; CALL Append
  ; apply Append (procedure)
  %t314 = load ptr, ptr %name__renamed_addr_s12186  ; renamed address
  %fat.315 = load {ptr, ptr}, ptr %t314
  ; apply Braced (function)
  %t316 = load ptr, ptr %set__renamed_addr_s12191  ; renamed address
  %fat.317 = load {ptr, ptr}, ptr %t316
  %t318 = getelementptr [0 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.319 = insertvalue {ptr, ptr} undef, ptr %t318, 0
  %fat.320 = insertvalue {ptr, ptr} %fat.data.319, ptr @.bnd32, 1
  %t321 = call {ptr, ptr} @braced_s12180(ptr %__frame_base, {ptr, ptr} %fat.317, {ptr, ptr} %fat.320)
  %t322 = getelementptr [1 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.323 = insertvalue {ptr, ptr} undef, ptr %t322, 0
  %fat.324 = insertvalue {ptr, ptr} %fat.data.323, ptr @.bnd33, 1
  ; apply Whole_Image (function)
  ; apply Long (type conversion)
  ; apply Cells (symbol)
  %t326 = load ptr, ptr %entry_item__renamed_addr_s12189  ; renamed address
  %t327 = getelementptr i8, ptr %t326, i64 20  ; field
  %t328 = load i32, ptr %t327  ; .First
  %index.below.first.329 = icmp slt i32 %t328, 1
  %index.above.last.330 = icmp sgt i32 %t328, 32768
  %t331 = or i1 %index.below.first.329, %index.above.last.330
  br i1 %t331, label %L586, label %L587, !prof !0
L586:
  br label %L555  ; index check failed
L587:
  %t332 = zext i32 %t328 to i64
  %elt.offset.333 = sub nsw i64 %t332, 1  ; index - A'FIRST
  %a.elt.addr.334 = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset.333  ; &A (I)
  %a.elt = load i64, ptr %a.elt.addr.334  ; A (I)
  ; bound check omitted: the operands confine the value to Long
  %t336 = call {ptr, ptr} @sparrow__metrics__whole_image_s3903280918(i64 %a.elt)
  %a.bounds.338 = extractvalue {ptr, ptr} %fat.315, 1
  %a1.first.addr.339 = getelementptr inbounds i32, ptr %a.bounds.338, i32 0
  %a1.first.340 = load i32, ptr %a1.first.addr.339
  %a1.last.addr.341 = getelementptr inbounds i32, ptr %a.bounds.338, i32 1
  %a1.last.342 = load i32, ptr %a1.last.addr.341
  %a.data.343 = extractvalue {ptr, ptr} %fat.315, 0
  %a.bounds.344 = extractvalue {ptr, ptr} %t321, 1
  %a1.first.addr.345 = getelementptr inbounds i32, ptr %a.bounds.344, i32 0
  %a1.first.346 = load i32, ptr %a1.first.addr.345
  %a1.last.addr.347 = getelementptr inbounds i32, ptr %a.bounds.344, i32 1
  %a1.last.348 = load i32, ptr %a1.last.addr.347
  %a.data.349 = extractvalue {ptr, ptr} %t321, 0
  %a.bounds.350 = extractvalue {ptr, ptr} %fat.324, 1
  %a1.first.addr.351 = getelementptr inbounds i32, ptr %a.bounds.350, i32 0
  %a1.first.352 = load i32, ptr %a1.first.addr.351
  %a1.last.addr.353 = getelementptr inbounds i32, ptr %a.bounds.350, i32 1
  %a1.last.354 = load i32, ptr %a1.last.addr.353
  %a.data.355 = extractvalue {ptr, ptr} %fat.324, 0
  %a.bounds.356 = extractvalue {ptr, ptr} %t336, 1
  %a1.first.addr.357 = getelementptr inbounds i32, ptr %a.bounds.356, i32 0
  %a1.first.358 = load i32, ptr %a1.first.addr.357
  %a1.last.addr.359 = getelementptr inbounds i32, ptr %a.bounds.356, i32 1
  %a1.last.360 = load i32, ptr %a1.last.addr.359
  %a.data.361 = extractvalue {ptr, ptr} %t336, 0
  store i8 10, ptr %t362
  %fat.data.363 = insertvalue {ptr, ptr} undef, ptr %t362, 0
  %fat.364 = insertvalue {ptr, ptr} %fat.data.363, ptr @.bnd34, 1
  %a.bounds.365 = extractvalue {ptr, ptr} %fat.364, 1
  %a1.first.addr.366 = getelementptr inbounds i32, ptr %a.bounds.365, i32 0
  %a1.first.367 = load i32, ptr %a1.first.addr.366
  %a1.last.addr.368 = getelementptr inbounds i32, ptr %a.bounds.365, i32 1
  %a1.last.369 = load i32, ptr %a1.last.addr.368
  %a.data.370 = extractvalue {ptr, ptr} %fat.364, 0
  %t371 = sext i32 %a1.first.340 to i64
  %t372 = sext i32 %a1.last.342 to i64
  %t373 = sub i64 %t372, %t371
  %t374 = add i64 %t373, 1
  %t375 = icmp sgt i64 %t371, %t372
  %t376 = select i1 %t375, i64 0, i64 %t374
  %t377 = sext i32 %a1.first.346 to i64
  %t378 = sext i32 %a1.last.348 to i64
  %t379 = sub i64 %t378, %t377
  %t380 = add i64 %t379, 1
  %t381 = icmp sgt i64 %t377, %t378
  %t382 = select i1 %t381, i64 0, i64 %t380
  %t383 = add i64 %t376, %t382
  %t384 = sext i32 %a1.first.352 to i64
  %t385 = sext i32 %a1.last.354 to i64
  %t386 = sub i64 %t385, %t384
  %t387 = add i64 %t386, 1
  %t388 = icmp sgt i64 %t384, %t385
  %t389 = select i1 %t388, i64 0, i64 %t387
  %t390 = add i64 %t383, %t389
  %t391 = sext i32 %a1.first.358 to i64
  %t392 = sext i32 %a1.last.360 to i64
  %t393 = sub i64 %t392, %t391
  %t394 = add i64 %t393, 1
  %t395 = icmp sgt i64 %t391, %t392
  %t396 = select i1 %t395, i64 0, i64 %t394
  %t397 = add i64 %t390, %t396
  %t398 = sext i32 %a1.first.367 to i64
  %t399 = sext i32 %a1.last.369 to i64
  %t400 = sub i64 %t399, %t398
  %t401 = add i64 %t400, 1
  %t402 = icmp sgt i64 %t398, %t399
  %t403 = select i1 %t402, i64 0, i64 %t401
  %t404 = add i64 %t397, %t403
  %t405 = icmp eq i64 %t376, 0
  %t406 = select i1 %t405, i32 %a1.first.346, i32 %a1.first.340  ; result low (null-left → right's low)
  %t407 = icmp eq i64 %t383, 0
  %t408 = select i1 %t407, i32 %a1.first.352, i32 %t406  ; result low (null-left → right's low)
  %t409 = icmp eq i64 %t390, 0
  %t410 = select i1 %t409, i32 %a1.first.358, i32 %t408  ; result low (null-left → right's low)
  %t411 = icmp eq i64 %t397, 0
  %t412 = select i1 %t411, i32 %a1.first.367, i32 %t410  ; result low (null-left → right's low)
  %t413 = sext i32 %t412 to i64
  %t414 = add i64 %t413, %t404
  %t415 = sub i64 %t414, 1  ; low + total_len - 1
  %t416 = sext i32 %a1.last.369 to i64
  %t417 = select i1 %t411, i64 %t416, i64 %t415  ; result high (null-left → right's high)
  %t418 = icmp ne i64 %t404, 0
  %t420 = sext i32 2147483647 to i64
  %t421 = icmp sgt i64 %t417, %t420
  %t422 = and i1 %t421, %t418  ; upper-bound check (non-null result)
  br i1 %t422, label %L588, label %L589, !prof !0
L588:
  br label %L555  ; catenation result upper bound exceeds index subtype
L589:
  %a.block.bytes.423 = add i64 %t404, 8  ; bounds and elements together
  %a.bounds.424 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.423)
  %a.data.425 = getelementptr i8, ptr %a.bounds.424, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.425, ptr %a.data.343, i64 %t376, i1 false)
  %t426 = getelementptr i8, ptr %a.data.425, i64 %t376
  call void @llvm.memcpy.p0.p0.i64(ptr %t426, ptr %a.data.349, i64 %t382, i1 false)
  %t427 = add i64 %t376, %t382  ; past operand 2
  %t428 = getelementptr i8, ptr %a.data.425, i64 %t427
  call void @llvm.memcpy.p0.p0.i64(ptr %t428, ptr %a.data.355, i64 %t389, i1 false)
  %t429 = add i64 %t427, %t389  ; past operand 3
  %t430 = getelementptr i8, ptr %a.data.425, i64 %t429
  call void @llvm.memcpy.p0.p0.i64(ptr %t430, ptr %a.data.361, i64 %t396, i1 false)
  %t431 = add i64 %t429, %t396  ; past operand 4
  %t432 = getelementptr i8, ptr %a.data.425, i64 %t431
  call void @llvm.memcpy.p0.p0.i64(ptr %t432, ptr %a.data.370, i64 %t403, i1 false)
  %t433 = trunc i64 %t417 to i32
  %a1.first.addr.434 = getelementptr inbounds i32, ptr %a.bounds.424, i32 0
  store i32 %t412, ptr %a1.first.addr.434
  %a1.last.addr.435 = getelementptr inbounds i32, ptr %a.bounds.424, i32 1
  store i32 %t433, ptr %a1.last.addr.435
  %fat.data.436 = insertvalue {ptr, ptr} undef, ptr %a.data.425, 0
  %fat.437 = insertvalue {ptr, ptr} %fat.data.436, ptr %a.bounds.424, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12177, {ptr, ptr} %fat.437)
  br label %L583
L585:
  ; -- ELSE branch
  ; [sparrow-metrics.adb:332:25]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.439 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.439, ptr %ss.mark.438
  %t440 = load ptr, ptr %item__renamed_addr_s12184  ; renamed address
  %t441 = getelementptr i8, ptr %t440, i64 33  ; field
  %t442 = load {ptr, ptr}, ptr %t441  ; .Bounds
  %a.data.444 = extractvalue {ptr, ptr} %t442, 0
  %t445 = icmp eq ptr %a.data.444, null
  br i1 %t445, label %L590, label %L591, !prof !0
L590:
  br label %L555  ; access check (null dereference)
L591:
  store {ptr, ptr} %t442, ptr %t446
  store ptr %t446, ptr %bounds__renamed_addr_s12193
  ; [sparrow-metrics.adb:334:28]
  ; VAR Cumulative : i64
  %t447 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t448 = sext i32 %t447 to i64
  store i64 %t448, ptr %cumulative_s12195
  ; [sparrow-metrics.adb:336:28]
  ; FOR Offset IN  ... LOOP
  ; -- storage for loop parameter Offset
  ; -- compute range bounds
  %t449 = add i32 0, 0
  %t451 = load ptr, ptr %bounds__renamed_addr_s12193  ; renamed address
  %fat.452 = load {ptr, ptr}, ptr %t451
  %a.bounds.453 = extractvalue {ptr, ptr} %fat.452, 1
  %a1.first.addr.454 = getelementptr inbounds i32, ptr %a.bounds.453, i32 0
  %a1.first.455 = load i32, ptr %a1.first.addr.454
  %a1.last.addr.456 = getelementptr inbounds i32, ptr %a.bounds.453, i32 1
  %a1.last.457 = load i32, ptr %a1.last.addr.456
  %t458 = sext i32 %a1.first.455 to i64
  %t459 = sext i32 %a1.last.457 to i64
  %t460 = sub i64 %t459, %t458
  %t461 = add i64 %t460, 1
  %t462 = icmp sgt i64 %t458, %t459
  %t463 = select i1 %t462, i64 0, i64 %t461
  %t466 = sext i32 -2147483648 to i64
  %t467 = sext i32 2147483647 to i64
  %t468 = icmp sge i64 %t463, %t466
  %t469 = icmp sle i64 %t463, %t467
  %t470 = and i1 %t468, %t469
  br i1 %t470, label %L593, label %L592, !prof !1
L592:
  br label %L555  ; bound check
L593:
  %t471 = trunc i64 %t463 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Offset.range.null = icmp sgt i32 %t449, %t471
  br i1 %Offset.range.null, label %L597, label %L594, !prof !5  ; -> loop.exit / loop.init
L594:
  store i32 %t449, ptr %offset_s12196
  %iteration.mark.473 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L595
L595:
  %t474 = load i32, ptr %offset_s12196
  %ss.mark.entry.476 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.476, ptr %ss.mark.475
  ; [sparrow-metrics.adb:337:31]
  ; ASSIGN Cumulative :=
  %t477 = load i64, ptr %cumulative_s12195
  ; apply Long (type conversion)
  ; apply Cells (symbol)
  %t479 = load ptr, ptr %entry_item__renamed_addr_s12189  ; renamed address
  %t480 = getelementptr i8, ptr %t479, i64 20  ; field
  %t481 = load i32, ptr %t480  ; .First
  %t482 = load i32, ptr %offset_s12196
  %t484 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t481, i32 %t482)
  %t485 = extractvalue {i32, i1} %t484, 0
  %t486 = extractvalue {i32, i1} %t484, 1
  br i1 %t486, label %L598, label %L599, !prof !0
L598:
  br label %L555  ; arithmetic overflow
L599:
  %index.below.first.487 = icmp slt i32 %t485, 1
  %index.above.last.488 = icmp sgt i32 %t485, 32768
  %t489 = or i1 %index.below.first.487, %index.above.last.488
  br i1 %t489, label %L600, label %L601, !prof !0
L600:
  br label %L555  ; index check failed
L601:
  %t490 = zext i32 %t485 to i64
  %elt.offset.491 = sub nsw i64 %t490, 1  ; index - A'FIRST
  %a.elt.addr.492 = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset.491  ; &A (I)
  %a.elt.493 = load i64, ptr %a.elt.addr.492  ; A (I)
  ; bound check omitted: the operands confine the value to Long
  %t495 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t477, i64 %a.elt.493)
  %t496 = extractvalue {i64, i1} %t495, 0
  %t497 = extractvalue {i64, i1} %t495, 1
  br i1 %t497, label %L602, label %L603, !prof !0
L602:
  br label %L555  ; arithmetic overflow
L603:
  store i64 %t496, ptr %cumulative_s12195  ; assignment
  ; [sparrow-metrics.adb:338:31]
  ; CALL Append
  ; apply Append (procedure)
  %t500 = load ptr, ptr %name__renamed_addr_s12186  ; renamed address
  %fat.501 = load {ptr, ptr}, ptr %t500
  %t502 = getelementptr [7 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.503 = insertvalue {ptr, ptr} undef, ptr %t502, 0
  %fat.504 = insertvalue {ptr, ptr} %fat.data.503, ptr @.bnd35, 1
  ; apply Braced (function)
  %t505 = load ptr, ptr %set__renamed_addr_s12191  ; renamed address
  %fat.506 = load {ptr, ptr}, ptr %t505
  %t507 = getelementptr [4 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.508 = insertvalue {ptr, ptr} undef, ptr %t507, 0
  %fat.509 = insertvalue {ptr, ptr} %fat.data.508, ptr @.bnd36, 1
  ; [sparrow-metrics.adb:340:63]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t510 = load i32, ptr %offset_s12196
  %t512 = load ptr, ptr %bounds__renamed_addr_s12193  ; renamed address
  %fat.513 = load {ptr, ptr}, ptr %t512
  %a.bounds.514 = extractvalue {ptr, ptr} %fat.513, 1
  %a1.first.addr.515 = getelementptr inbounds i32, ptr %a.bounds.514, i32 0
  %a1.first.516 = load i32, ptr %a1.first.addr.515
  %a1.last.addr.517 = getelementptr inbounds i32, ptr %a.bounds.514, i32 1
  %a1.last.518 = load i32, ptr %a1.last.addr.517
  %t519 = sext i32 %a1.first.516 to i64
  %t520 = sext i32 %a1.last.518 to i64
  %t521 = sub i64 %t520, %t519
  %t522 = add i64 %t521, 1
  %t523 = icmp sgt i64 %t519, %t520
  %t524 = select i1 %t523, i64 0, i64 %t522
  %t526 = sext i32 %t510 to i64
  %t525 = icmp eq i64 %t526, %t524
  %t527 = zext i1 %t525 to i8
  %t528 = icmp ne i8 %t527, 0
  br i1 %t528, label %L605, label %L606  ; IF expression condition
L605:
  %t529 = getelementptr [4 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.530 = insertvalue {ptr, ptr} undef, ptr %t529, 0
  %fat.531 = insertvalue {ptr, ptr} %fat.data.530, ptr @.bnd37, 1
  br label %L607
L607:
  br label %L604
L606:
  ; apply Bound_Image (function)
  ; apply Bounds (symbol)
  %t532 = load ptr, ptr %bounds__renamed_addr_s12193  ; renamed address
  %fat.533 = load {ptr, ptr}, ptr %t532
  %a.data.534 = extractvalue {ptr, ptr} %fat.533, 0
  %a.bounds.535 = extractvalue {ptr, ptr} %fat.533, 1
  %a1.first.addr.536 = getelementptr inbounds i32, ptr %a.bounds.535, i32 0
  %a1.first.537 = load i32, ptr %a1.first.addr.536
  %a1.last.addr.538 = getelementptr inbounds i32, ptr %a.bounds.535, i32 1
  %a1.last.539 = load i32, ptr %a1.last.addr.538
  %t541 = load ptr, ptr %bounds__renamed_addr_s12193  ; renamed address
  %fat.542 = load {ptr, ptr}, ptr %t541
  %a.bounds.543 = extractvalue {ptr, ptr} %fat.542, 1
  %a1.first.addr.544 = getelementptr inbounds i32, ptr %a.bounds.543, i32 0
  %a1.first.545 = load i32, ptr %a1.first.addr.544
  %t546 = load i32, ptr %offset_s12196
  %t548 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.545, i32 %t546)
  %t549 = extractvalue {i32, i1} %t548, 0
  %t550 = extractvalue {i32, i1} %t548, 1
  br i1 %t550, label %L608, label %L609, !prof !0
L608:
  br label %L555  ; arithmetic overflow
L609:
  %a.last = sext i32 %t549 to i64
  %t552 = sext i32 %a1.first.537 to i64
  %t553 = sext i32 %a1.last.539 to i64
  %index.offset = sub i64 %a.last, %t552  ; index - first
  %t555 = sub i64 %t553, %t552
  %t556 = add i64 %t555, 1
  %t557 = icmp slt i64 %t556, 1
  %index.room = select i1 %t557, i64 0, i64 %t556  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L610, label %L611, !prof !0
L610:
  br label %L555  ; index check failed
L611:
  %t560 = sext i32 %t549 to i64
  %t561 = sext i32 %a1.first.537 to i64
  %elt.offset.562 = sub nsw i64 %t560, %t561  ; index - A'FIRST
  %a.elt.addr.563 = getelementptr inbounds double, ptr %a.data.534, i64 %elt.offset.562  ; &A (I)
  %a.elt.564 = load double, ptr %a.elt.addr.563  ; A (I)
  %t565 = call {ptr, ptr} @sparrow__metrics__bound_image_s3926257781(double %a.elt.564)
  br label %L612
L612:
  br label %L604
L604:
  %t566 = phi {ptr, ptr} [ %fat.531, %L607 ], [ %t565, %L612 ]
  %t567 = getelementptr [1 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.568 = insertvalue {ptr, ptr} undef, ptr %t567, 0
  %fat.569 = insertvalue {ptr, ptr} %fat.data.568, ptr @.bnd38, 1
  %a.bounds.570 = extractvalue {ptr, ptr} %fat.509, 1
  %a1.first.addr.571 = getelementptr inbounds i32, ptr %a.bounds.570, i32 0
  %a1.first.572 = load i32, ptr %a1.first.addr.571
  %a1.last.addr.573 = getelementptr inbounds i32, ptr %a.bounds.570, i32 1
  %a1.last.574 = load i32, ptr %a1.last.addr.573
  %a.data.575 = extractvalue {ptr, ptr} %fat.509, 0
  %a.bounds.576 = extractvalue {ptr, ptr} %t566, 1
  %a1.first.addr.577 = getelementptr inbounds i32, ptr %a.bounds.576, i32 0
  %a1.first.578 = load i32, ptr %a1.first.addr.577
  %a1.last.addr.579 = getelementptr inbounds i32, ptr %a.bounds.576, i32 1
  %a1.last.580 = load i32, ptr %a1.last.addr.579
  %a.data.581 = extractvalue {ptr, ptr} %t566, 0
  %a.bounds.582 = extractvalue {ptr, ptr} %fat.569, 1
  %a1.first.addr.583 = getelementptr inbounds i32, ptr %a.bounds.582, i32 0
  %a1.first.584 = load i32, ptr %a1.first.addr.583
  %a1.last.addr.585 = getelementptr inbounds i32, ptr %a.bounds.582, i32 1
  %a1.last.586 = load i32, ptr %a1.last.addr.585
  %a.data.587 = extractvalue {ptr, ptr} %fat.569, 0
  %t588 = sext i32 %a1.first.572 to i64
  %t589 = sext i32 %a1.last.574 to i64
  %t590 = sub i64 %t589, %t588
  %t591 = add i64 %t590, 1
  %t592 = icmp sgt i64 %t588, %t589
  %t593 = select i1 %t592, i64 0, i64 %t591
  %t594 = sext i32 %a1.first.578 to i64
  %t595 = sext i32 %a1.last.580 to i64
  %t596 = sub i64 %t595, %t594
  %t597 = add i64 %t596, 1
  %t598 = icmp sgt i64 %t594, %t595
  %t599 = select i1 %t598, i64 0, i64 %t597
  %t600 = add i64 %t593, %t599
  %t601 = sext i32 %a1.first.584 to i64
  %t602 = sext i32 %a1.last.586 to i64
  %t603 = sub i64 %t602, %t601
  %t604 = add i64 %t603, 1
  %t605 = icmp sgt i64 %t601, %t602
  %t606 = select i1 %t605, i64 0, i64 %t604
  %t607 = add i64 %t600, %t606
  %t608 = icmp eq i64 %t593, 0
  %t609 = select i1 %t608, i32 %a1.first.578, i32 %a1.first.572  ; result low (null-left → right's low)
  %t610 = icmp eq i64 %t600, 0
  %t611 = select i1 %t610, i32 %a1.first.584, i32 %t609  ; result low (null-left → right's low)
  %t612 = sext i32 %t611 to i64
  %t613 = add i64 %t612, %t607
  %t614 = sub i64 %t613, 1  ; low + total_len - 1
  %t615 = sext i32 %a1.last.586 to i64
  %t616 = select i1 %t610, i64 %t615, i64 %t614  ; result high (null-left → right's high)
  %t617 = icmp ne i64 %t607, 0
  %t619 = sext i32 2147483647 to i64
  %t620 = icmp sgt i64 %t616, %t619
  %t621 = and i1 %t620, %t617  ; upper-bound check (non-null result)
  br i1 %t621, label %L613, label %L614, !prof !0
L613:
  br label %L555  ; catenation result upper bound exceeds index subtype
L614:
  %a.block.bytes.622 = add i64 %t607, 8  ; bounds and elements together
  %a.bounds.623 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.622)
  %a.data.624 = getelementptr i8, ptr %a.bounds.623, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.624, ptr %a.data.575, i64 %t593, i1 false)
  %t625 = getelementptr i8, ptr %a.data.624, i64 %t593
  call void @llvm.memcpy.p0.p0.i64(ptr %t625, ptr %a.data.581, i64 %t599, i1 false)
  %t626 = add i64 %t593, %t599  ; past operand 2
  %t627 = getelementptr i8, ptr %a.data.624, i64 %t626
  call void @llvm.memcpy.p0.p0.i64(ptr %t627, ptr %a.data.587, i64 %t606, i1 false)
  %t628 = trunc i64 %t616 to i32
  %a1.first.addr.629 = getelementptr inbounds i32, ptr %a.bounds.623, i32 0
  store i32 %t611, ptr %a1.first.addr.629
  %a1.last.addr.630 = getelementptr inbounds i32, ptr %a.bounds.623, i32 1
  store i32 %t628, ptr %a1.last.addr.630
  %fat.data.631 = insertvalue {ptr, ptr} undef, ptr %a.data.624, 0
  %fat.632 = insertvalue {ptr, ptr} %fat.data.631, ptr %a.bounds.623, 1
  %t633 = call {ptr, ptr} @braced_s12180(ptr %__frame_base, {ptr, ptr} %fat.506, {ptr, ptr} %fat.632)
  %t634 = getelementptr [1 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.635 = insertvalue {ptr, ptr} undef, ptr %t634, 0
  %fat.636 = insertvalue {ptr, ptr} %fat.data.635, ptr @.bnd39, 1
  ; apply Whole_Image (function)
  %t637 = load i64, ptr %cumulative_s12195
  %t638 = call {ptr, ptr} @sparrow__metrics__whole_image_s3903280918(i64 %t637)
  %a.bounds.640 = extractvalue {ptr, ptr} %fat.501, 1
  %a1.first.addr.641 = getelementptr inbounds i32, ptr %a.bounds.640, i32 0
  %a1.first.642 = load i32, ptr %a1.first.addr.641
  %a1.last.addr.643 = getelementptr inbounds i32, ptr %a.bounds.640, i32 1
  %a1.last.644 = load i32, ptr %a1.last.addr.643
  %a.data.645 = extractvalue {ptr, ptr} %fat.501, 0
  %a.bounds.646 = extractvalue {ptr, ptr} %fat.504, 1
  %a1.first.addr.647 = getelementptr inbounds i32, ptr %a.bounds.646, i32 0
  %a1.first.648 = load i32, ptr %a1.first.addr.647
  %a1.last.addr.649 = getelementptr inbounds i32, ptr %a.bounds.646, i32 1
  %a1.last.650 = load i32, ptr %a1.last.addr.649
  %a.data.651 = extractvalue {ptr, ptr} %fat.504, 0
  %a.bounds.652 = extractvalue {ptr, ptr} %t633, 1
  %a1.first.addr.653 = getelementptr inbounds i32, ptr %a.bounds.652, i32 0
  %a1.first.654 = load i32, ptr %a1.first.addr.653
  %a1.last.addr.655 = getelementptr inbounds i32, ptr %a.bounds.652, i32 1
  %a1.last.656 = load i32, ptr %a1.last.addr.655
  %a.data.657 = extractvalue {ptr, ptr} %t633, 0
  %a.bounds.658 = extractvalue {ptr, ptr} %fat.636, 1
  %a1.first.addr.659 = getelementptr inbounds i32, ptr %a.bounds.658, i32 0
  %a1.first.660 = load i32, ptr %a1.first.addr.659
  %a1.last.addr.661 = getelementptr inbounds i32, ptr %a.bounds.658, i32 1
  %a1.last.662 = load i32, ptr %a1.last.addr.661
  %a.data.663 = extractvalue {ptr, ptr} %fat.636, 0
  %a.bounds.664 = extractvalue {ptr, ptr} %t638, 1
  %a1.first.addr.665 = getelementptr inbounds i32, ptr %a.bounds.664, i32 0
  %a1.first.666 = load i32, ptr %a1.first.addr.665
  %a1.last.addr.667 = getelementptr inbounds i32, ptr %a.bounds.664, i32 1
  %a1.last.668 = load i32, ptr %a1.last.addr.667
  %a.data.669 = extractvalue {ptr, ptr} %t638, 0
  store i8 10, ptr %t670
  %fat.data.671 = insertvalue {ptr, ptr} undef, ptr %t670, 0
  %fat.672 = insertvalue {ptr, ptr} %fat.data.671, ptr @.bnd40, 1
  %a.bounds.673 = extractvalue {ptr, ptr} %fat.672, 1
  %a1.first.addr.674 = getelementptr inbounds i32, ptr %a.bounds.673, i32 0
  %a1.first.675 = load i32, ptr %a1.first.addr.674
  %a1.last.addr.676 = getelementptr inbounds i32, ptr %a.bounds.673, i32 1
  %a1.last.677 = load i32, ptr %a1.last.addr.676
  %a.data.678 = extractvalue {ptr, ptr} %fat.672, 0
  %t679 = sext i32 %a1.first.642 to i64
  %t680 = sext i32 %a1.last.644 to i64
  %t681 = sub i64 %t680, %t679
  %t682 = add i64 %t681, 1
  %t683 = icmp sgt i64 %t679, %t680
  %t684 = select i1 %t683, i64 0, i64 %t682
  %t685 = sext i32 %a1.first.648 to i64
  %t686 = sext i32 %a1.last.650 to i64
  %t687 = sub i64 %t686, %t685
  %t688 = add i64 %t687, 1
  %t689 = icmp sgt i64 %t685, %t686
  %t690 = select i1 %t689, i64 0, i64 %t688
  %t691 = add i64 %t684, %t690
  %t692 = sext i32 %a1.first.654 to i64
  %t693 = sext i32 %a1.last.656 to i64
  %t694 = sub i64 %t693, %t692
  %t695 = add i64 %t694, 1
  %t696 = icmp sgt i64 %t692, %t693
  %t697 = select i1 %t696, i64 0, i64 %t695
  %t698 = add i64 %t691, %t697
  %t699 = sext i32 %a1.first.660 to i64
  %t700 = sext i32 %a1.last.662 to i64
  %t701 = sub i64 %t700, %t699
  %t702 = add i64 %t701, 1
  %t703 = icmp sgt i64 %t699, %t700
  %t704 = select i1 %t703, i64 0, i64 %t702
  %t705 = add i64 %t698, %t704
  %t706 = sext i32 %a1.first.666 to i64
  %t707 = sext i32 %a1.last.668 to i64
  %t708 = sub i64 %t707, %t706
  %t709 = add i64 %t708, 1
  %t710 = icmp sgt i64 %t706, %t707
  %t711 = select i1 %t710, i64 0, i64 %t709
  %t712 = add i64 %t705, %t711
  %t713 = sext i32 %a1.first.675 to i64
  %t714 = sext i32 %a1.last.677 to i64
  %t715 = sub i64 %t714, %t713
  %t716 = add i64 %t715, 1
  %t717 = icmp sgt i64 %t713, %t714
  %t718 = select i1 %t717, i64 0, i64 %t716
  %t719 = add i64 %t712, %t718
  %t720 = icmp eq i64 %t684, 0
  %t721 = select i1 %t720, i32 %a1.first.648, i32 %a1.first.642  ; result low (null-left → right's low)
  %t722 = icmp eq i64 %t691, 0
  %t723 = select i1 %t722, i32 %a1.first.654, i32 %t721  ; result low (null-left → right's low)
  %t724 = icmp eq i64 %t698, 0
  %t725 = select i1 %t724, i32 %a1.first.660, i32 %t723  ; result low (null-left → right's low)
  %t726 = icmp eq i64 %t705, 0
  %t727 = select i1 %t726, i32 %a1.first.666, i32 %t725  ; result low (null-left → right's low)
  %t728 = icmp eq i64 %t712, 0
  %t729 = select i1 %t728, i32 %a1.first.675, i32 %t727  ; result low (null-left → right's low)
  %t730 = sext i32 %t729 to i64
  %t731 = add i64 %t730, %t719
  %t732 = sub i64 %t731, 1  ; low + total_len - 1
  %t733 = sext i32 %a1.last.677 to i64
  %t734 = select i1 %t728, i64 %t733, i64 %t732  ; result high (null-left → right's high)
  %t735 = icmp ne i64 %t719, 0
  %t737 = sext i32 2147483647 to i64
  %t738 = icmp sgt i64 %t734, %t737
  %t739 = and i1 %t738, %t735  ; upper-bound check (non-null result)
  br i1 %t739, label %L615, label %L616, !prof !0
L615:
  br label %L555  ; catenation result upper bound exceeds index subtype
L616:
  %a.block.bytes.740 = add i64 %t719, 8  ; bounds and elements together
  %a.bounds.741 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.740)
  %a.data.742 = getelementptr i8, ptr %a.bounds.741, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.742, ptr %a.data.645, i64 %t684, i1 false)
  %t743 = getelementptr i8, ptr %a.data.742, i64 %t684
  call void @llvm.memcpy.p0.p0.i64(ptr %t743, ptr %a.data.651, i64 %t690, i1 false)
  %t744 = add i64 %t684, %t690  ; past operand 2
  %t745 = getelementptr i8, ptr %a.data.742, i64 %t744
  call void @llvm.memcpy.p0.p0.i64(ptr %t745, ptr %a.data.657, i64 %t697, i1 false)
  %t746 = add i64 %t744, %t697  ; past operand 3
  %t747 = getelementptr i8, ptr %a.data.742, i64 %t746
  call void @llvm.memcpy.p0.p0.i64(ptr %t747, ptr %a.data.663, i64 %t704, i1 false)
  %t748 = add i64 %t746, %t704  ; past operand 4
  %t749 = getelementptr i8, ptr %a.data.742, i64 %t748
  call void @llvm.memcpy.p0.p0.i64(ptr %t749, ptr %a.data.669, i64 %t711, i1 false)
  %t750 = add i64 %t748, %t711  ; past operand 5
  %t751 = getelementptr i8, ptr %a.data.742, i64 %t750
  call void @llvm.memcpy.p0.p0.i64(ptr %t751, ptr %a.data.678, i64 %t718, i1 false)
  %t752 = trunc i64 %t734 to i32
  %a1.first.addr.753 = getelementptr inbounds i32, ptr %a.bounds.741, i32 0
  store i32 %t729, ptr %a1.first.addr.753
  %a1.last.addr.754 = getelementptr inbounds i32, ptr %a.bounds.741, i32 1
  store i32 %t752, ptr %a1.last.addr.754
  %fat.data.755 = insertvalue {ptr, ptr} undef, ptr %a.data.742, 0
  %fat.756 = insertvalue {ptr, ptr} %fat.data.755, ptr %a.bounds.741, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12177, {ptr, ptr} %fat.756)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.475
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L596
L596:
  %Offset.at.last = icmp eq i32 %t474, %t471
  br i1 %Offset.at.last, label %L597, label %L617  ; -> loop.exit / loop.inc
L617:
  %t759 = add nsw i32 %t474, 1
  store i32 %t759, ptr %offset_s12196
  br label %L595
L597:
  ; [sparrow-metrics.adb:345:28]
  ; CALL Append
  ; apply Append (procedure)
  %t761 = load ptr, ptr %name__renamed_addr_s12186  ; renamed address
  %fat.762 = load {ptr, ptr}, ptr %t761
  %t763 = getelementptr [4 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.764 = insertvalue {ptr, ptr} undef, ptr %t763, 0
  %fat.765 = insertvalue {ptr, ptr} %fat.data.764, ptr @.bnd41, 1
  ; apply Braced (function)
  %t766 = load ptr, ptr %set__renamed_addr_s12191  ; renamed address
  %fat.767 = load {ptr, ptr}, ptr %t766
  %t768 = getelementptr [0 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.769 = insertvalue {ptr, ptr} undef, ptr %t768, 0
  %fat.770 = insertvalue {ptr, ptr} %fat.data.769, ptr @.bnd42, 1
  %t771 = call {ptr, ptr} @braced_s12180(ptr %__frame_base, {ptr, ptr} %fat.767, {ptr, ptr} %fat.770)
  %t772 = getelementptr [1 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.773 = insertvalue {ptr, ptr} undef, ptr %t772, 0
  %fat.774 = insertvalue {ptr, ptr} %fat.data.773, ptr @.bnd43, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  ; apply Cells (symbol)
  %t776 = load ptr, ptr %entry_item__renamed_addr_s12189  ; renamed address
  %t777 = getelementptr i8, ptr %t776, i64 20  ; field
  %t778 = load i32, ptr %t777  ; .First
  %t780 = load ptr, ptr %bounds__renamed_addr_s12193  ; renamed address
  %fat.781 = load {ptr, ptr}, ptr %t780
  %a.bounds.782 = extractvalue {ptr, ptr} %fat.781, 1
  %a1.first.addr.783 = getelementptr inbounds i32, ptr %a.bounds.782, i32 0
  %a1.first.784 = load i32, ptr %a1.first.addr.783
  %a1.last.addr.785 = getelementptr inbounds i32, ptr %a.bounds.782, i32 1
  %a1.last.786 = load i32, ptr %a1.last.addr.785
  %t787 = sext i32 %a1.first.784 to i64
  %t788 = sext i32 %a1.last.786 to i64
  %t789 = sub i64 %t788, %t787
  %t790 = add i64 %t789, 1
  %t791 = icmp sgt i64 %t787, %t788
  %t792 = select i1 %t791, i64 0, i64 %t790
  %t794 = sext i32 %t778 to i64
  %t795 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t794, i64 %t792)
  %t796 = extractvalue {i64, i1} %t795, 0
  %t797 = extractvalue {i64, i1} %t795, 1
  br i1 %t797, label %L618, label %L619, !prof !0
L618:
  br label %L555  ; arithmetic overflow
L619:
  %t798 = add i32 0, 1
  %t800 = sext i32 %t798 to i64
  %t801 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t796, i64 %t800)
  %t802 = extractvalue {i64, i1} %t801, 0
  %t803 = extractvalue {i64, i1} %t801, 1
  br i1 %t803, label %L620, label %L621, !prof !0
L620:
  br label %L555  ; arithmetic overflow
L621:
  %t804 = trunc i64 %t802 to i32
  %index.below.first.805 = icmp slt i32 %t804, 1
  %index.above.last.806 = icmp sgt i32 %t804, 32768
  %t807 = or i1 %index.below.first.805, %index.above.last.806
  br i1 %t807, label %L622, label %L623, !prof !0
L622:
  br label %L555  ; index check failed
L623:
  %t808 = zext i32 %t804 to i64
  %elt.offset.809 = sub nsw i64 %t808, 1  ; index - A'FIRST
  %a.elt.addr.810 = getelementptr inbounds i64, ptr @sparrow__metrics__cells, i64 %elt.offset.809  ; &A (I)
  %a.elt.811 = load i64, ptr %a.elt.addr.810  ; A (I)
  ; bound check omitted: the operands confine the value to Long
  %t812 = call {ptr, ptr} @sparrow__metrics__decimal_image_s3903280918(i64 %a.elt.811)
  %a.bounds.814 = extractvalue {ptr, ptr} %fat.762, 1
  %a1.first.addr.815 = getelementptr inbounds i32, ptr %a.bounds.814, i32 0
  %a1.first.816 = load i32, ptr %a1.first.addr.815
  %a1.last.addr.817 = getelementptr inbounds i32, ptr %a.bounds.814, i32 1
  %a1.last.818 = load i32, ptr %a1.last.addr.817
  %a.data.819 = extractvalue {ptr, ptr} %fat.762, 0
  %a.bounds.820 = extractvalue {ptr, ptr} %fat.765, 1
  %a1.first.addr.821 = getelementptr inbounds i32, ptr %a.bounds.820, i32 0
  %a1.first.822 = load i32, ptr %a1.first.addr.821
  %a1.last.addr.823 = getelementptr inbounds i32, ptr %a.bounds.820, i32 1
  %a1.last.824 = load i32, ptr %a1.last.addr.823
  %a.data.825 = extractvalue {ptr, ptr} %fat.765, 0
  %a.bounds.826 = extractvalue {ptr, ptr} %t771, 1
  %a1.first.addr.827 = getelementptr inbounds i32, ptr %a.bounds.826, i32 0
  %a1.first.828 = load i32, ptr %a1.first.addr.827
  %a1.last.addr.829 = getelementptr inbounds i32, ptr %a.bounds.826, i32 1
  %a1.last.830 = load i32, ptr %a1.last.addr.829
  %a.data.831 = extractvalue {ptr, ptr} %t771, 0
  %a.bounds.832 = extractvalue {ptr, ptr} %fat.774, 1
  %a1.first.addr.833 = getelementptr inbounds i32, ptr %a.bounds.832, i32 0
  %a1.first.834 = load i32, ptr %a1.first.addr.833
  %a1.last.addr.835 = getelementptr inbounds i32, ptr %a.bounds.832, i32 1
  %a1.last.836 = load i32, ptr %a1.last.addr.835
  %a.data.837 = extractvalue {ptr, ptr} %fat.774, 0
  %a.bounds.838 = extractvalue {ptr, ptr} %t812, 1
  %a1.first.addr.839 = getelementptr inbounds i32, ptr %a.bounds.838, i32 0
  %a1.first.840 = load i32, ptr %a1.first.addr.839
  %a1.last.addr.841 = getelementptr inbounds i32, ptr %a.bounds.838, i32 1
  %a1.last.842 = load i32, ptr %a1.last.addr.841
  %a.data.843 = extractvalue {ptr, ptr} %t812, 0
  store i8 10, ptr %t844
  %fat.data.845 = insertvalue {ptr, ptr} undef, ptr %t844, 0
  %fat.846 = insertvalue {ptr, ptr} %fat.data.845, ptr @.bnd44, 1
  %a.bounds.847 = extractvalue {ptr, ptr} %fat.846, 1
  %a1.first.addr.848 = getelementptr inbounds i32, ptr %a.bounds.847, i32 0
  %a1.first.849 = load i32, ptr %a1.first.addr.848
  %a1.last.addr.850 = getelementptr inbounds i32, ptr %a.bounds.847, i32 1
  %a1.last.851 = load i32, ptr %a1.last.addr.850
  %a.data.852 = extractvalue {ptr, ptr} %fat.846, 0
  %t853 = sext i32 %a1.first.816 to i64
  %t854 = sext i32 %a1.last.818 to i64
  %t855 = sub i64 %t854, %t853
  %t856 = add i64 %t855, 1
  %t857 = icmp sgt i64 %t853, %t854
  %t858 = select i1 %t857, i64 0, i64 %t856
  %t859 = sext i32 %a1.first.822 to i64
  %t860 = sext i32 %a1.last.824 to i64
  %t861 = sub i64 %t860, %t859
  %t862 = add i64 %t861, 1
  %t863 = icmp sgt i64 %t859, %t860
  %t864 = select i1 %t863, i64 0, i64 %t862
  %t865 = add i64 %t858, %t864
  %t866 = sext i32 %a1.first.828 to i64
  %t867 = sext i32 %a1.last.830 to i64
  %t868 = sub i64 %t867, %t866
  %t869 = add i64 %t868, 1
  %t870 = icmp sgt i64 %t866, %t867
  %t871 = select i1 %t870, i64 0, i64 %t869
  %t872 = add i64 %t865, %t871
  %t873 = sext i32 %a1.first.834 to i64
  %t874 = sext i32 %a1.last.836 to i64
  %t875 = sub i64 %t874, %t873
  %t876 = add i64 %t875, 1
  %t877 = icmp sgt i64 %t873, %t874
  %t878 = select i1 %t877, i64 0, i64 %t876
  %t879 = add i64 %t872, %t878
  %t880 = sext i32 %a1.first.840 to i64
  %t881 = sext i32 %a1.last.842 to i64
  %t882 = sub i64 %t881, %t880
  %t883 = add i64 %t882, 1
  %t884 = icmp sgt i64 %t880, %t881
  %t885 = select i1 %t884, i64 0, i64 %t883
  %t886 = add i64 %t879, %t885
  %t887 = sext i32 %a1.first.849 to i64
  %t888 = sext i32 %a1.last.851 to i64
  %t889 = sub i64 %t888, %t887
  %t890 = add i64 %t889, 1
  %t891 = icmp sgt i64 %t887, %t888
  %t892 = select i1 %t891, i64 0, i64 %t890
  %t893 = add i64 %t886, %t892
  %t894 = icmp eq i64 %t858, 0
  %t895 = select i1 %t894, i32 %a1.first.822, i32 %a1.first.816  ; result low (null-left → right's low)
  %t896 = icmp eq i64 %t865, 0
  %t897 = select i1 %t896, i32 %a1.first.828, i32 %t895  ; result low (null-left → right's low)
  %t898 = icmp eq i64 %t872, 0
  %t899 = select i1 %t898, i32 %a1.first.834, i32 %t897  ; result low (null-left → right's low)
  %t900 = icmp eq i64 %t879, 0
  %t901 = select i1 %t900, i32 %a1.first.840, i32 %t899  ; result low (null-left → right's low)
  %t902 = icmp eq i64 %t886, 0
  %t903 = select i1 %t902, i32 %a1.first.849, i32 %t901  ; result low (null-left → right's low)
  %t904 = sext i32 %t903 to i64
  %t905 = add i64 %t904, %t893
  %t906 = sub i64 %t905, 1  ; low + total_len - 1
  %t907 = sext i32 %a1.last.851 to i64
  %t908 = select i1 %t902, i64 %t907, i64 %t906  ; result high (null-left → right's high)
  %t909 = icmp ne i64 %t893, 0
  %t911 = sext i32 2147483647 to i64
  %t912 = icmp sgt i64 %t908, %t911
  %t913 = and i1 %t912, %t909  ; upper-bound check (non-null result)
  br i1 %t913, label %L624, label %L625, !prof !0
L624:
  br label %L555  ; catenation result upper bound exceeds index subtype
L625:
  %a.block.bytes.914 = add i64 %t893, 8  ; bounds and elements together
  %a.bounds.915 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.914)
  %a.data.916 = getelementptr i8, ptr %a.bounds.915, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.916, ptr %a.data.819, i64 %t858, i1 false)
  %t917 = getelementptr i8, ptr %a.data.916, i64 %t858
  call void @llvm.memcpy.p0.p0.i64(ptr %t917, ptr %a.data.825, i64 %t864, i1 false)
  %t918 = add i64 %t858, %t864  ; past operand 2
  %t919 = getelementptr i8, ptr %a.data.916, i64 %t918
  call void @llvm.memcpy.p0.p0.i64(ptr %t919, ptr %a.data.831, i64 %t871, i1 false)
  %t920 = add i64 %t918, %t871  ; past operand 3
  %t921 = getelementptr i8, ptr %a.data.916, i64 %t920
  call void @llvm.memcpy.p0.p0.i64(ptr %t921, ptr %a.data.837, i64 %t878, i1 false)
  %t922 = add i64 %t920, %t878  ; past operand 4
  %t923 = getelementptr i8, ptr %a.data.916, i64 %t922
  call void @llvm.memcpy.p0.p0.i64(ptr %t923, ptr %a.data.843, i64 %t885, i1 false)
  %t924 = add i64 %t922, %t885  ; past operand 5
  %t925 = getelementptr i8, ptr %a.data.916, i64 %t924
  call void @llvm.memcpy.p0.p0.i64(ptr %t925, ptr %a.data.852, i64 %t892, i1 false)
  %t926 = trunc i64 %t908 to i32
  %a1.first.addr.927 = getelementptr inbounds i32, ptr %a.bounds.915, i32 0
  store i32 %t903, ptr %a1.first.addr.927
  %a1.last.addr.928 = getelementptr inbounds i32, ptr %a.bounds.915, i32 1
  store i32 %t926, ptr %a1.last.addr.928
  %fat.data.929 = insertvalue {ptr, ptr} undef, ptr %a.data.916, 0
  %fat.930 = insertvalue {ptr, ptr} %fat.data.929, ptr %a.bounds.915, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12177, {ptr, ptr} %fat.930)
  ; [sparrow-metrics.adb:349:28]
  ; CALL Append
  ; apply Append (procedure)
  %t932 = load ptr, ptr %name__renamed_addr_s12186  ; renamed address
  %fat.933 = load {ptr, ptr}, ptr %t932
  %t934 = getelementptr [6 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.935 = insertvalue {ptr, ptr} undef, ptr %t934, 0
  %fat.936 = insertvalue {ptr, ptr} %fat.data.935, ptr @.bnd45, 1
  ; apply Braced (function)
  %t937 = load ptr, ptr %set__renamed_addr_s12191  ; renamed address
  %fat.938 = load {ptr, ptr}, ptr %t937
  %t939 = getelementptr [0 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.940 = insertvalue {ptr, ptr} undef, ptr %t939, 0
  %fat.941 = insertvalue {ptr, ptr} %fat.data.940, ptr @.bnd46, 1
  %t942 = call {ptr, ptr} @braced_s12180(ptr %__frame_base, {ptr, ptr} %fat.938, {ptr, ptr} %fat.941)
  %t943 = getelementptr [1 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.944 = insertvalue {ptr, ptr} undef, ptr %t943, 0
  %fat.945 = insertvalue {ptr, ptr} %fat.data.944, ptr @.bnd47, 1
  ; apply Whole_Image (function)
  %t946 = load i64, ptr %cumulative_s12195
  %t947 = call {ptr, ptr} @sparrow__metrics__whole_image_s3903280918(i64 %t946)
  %a.bounds.949 = extractvalue {ptr, ptr} %fat.933, 1
  %a1.first.addr.950 = getelementptr inbounds i32, ptr %a.bounds.949, i32 0
  %a1.first.951 = load i32, ptr %a1.first.addr.950
  %a1.last.addr.952 = getelementptr inbounds i32, ptr %a.bounds.949, i32 1
  %a1.last.953 = load i32, ptr %a1.last.addr.952
  %a.data.954 = extractvalue {ptr, ptr} %fat.933, 0
  %a.bounds.955 = extractvalue {ptr, ptr} %fat.936, 1
  %a1.first.addr.956 = getelementptr inbounds i32, ptr %a.bounds.955, i32 0
  %a1.first.957 = load i32, ptr %a1.first.addr.956
  %a1.last.addr.958 = getelementptr inbounds i32, ptr %a.bounds.955, i32 1
  %a1.last.959 = load i32, ptr %a1.last.addr.958
  %a.data.960 = extractvalue {ptr, ptr} %fat.936, 0
  %a.bounds.961 = extractvalue {ptr, ptr} %t942, 1
  %a1.first.addr.962 = getelementptr inbounds i32, ptr %a.bounds.961, i32 0
  %a1.first.963 = load i32, ptr %a1.first.addr.962
  %a1.last.addr.964 = getelementptr inbounds i32, ptr %a.bounds.961, i32 1
  %a1.last.965 = load i32, ptr %a1.last.addr.964
  %a.data.966 = extractvalue {ptr, ptr} %t942, 0
  %a.bounds.967 = extractvalue {ptr, ptr} %fat.945, 1
  %a1.first.addr.968 = getelementptr inbounds i32, ptr %a.bounds.967, i32 0
  %a1.first.969 = load i32, ptr %a1.first.addr.968
  %a1.last.addr.970 = getelementptr inbounds i32, ptr %a.bounds.967, i32 1
  %a1.last.971 = load i32, ptr %a1.last.addr.970
  %a.data.972 = extractvalue {ptr, ptr} %fat.945, 0
  %a.bounds.973 = extractvalue {ptr, ptr} %t947, 1
  %a1.first.addr.974 = getelementptr inbounds i32, ptr %a.bounds.973, i32 0
  %a1.first.975 = load i32, ptr %a1.first.addr.974
  %a1.last.addr.976 = getelementptr inbounds i32, ptr %a.bounds.973, i32 1
  %a1.last.977 = load i32, ptr %a1.last.addr.976
  %a.data.978 = extractvalue {ptr, ptr} %t947, 0
  store i8 10, ptr %t979
  %fat.data.980 = insertvalue {ptr, ptr} undef, ptr %t979, 0
  %fat.981 = insertvalue {ptr, ptr} %fat.data.980, ptr @.bnd48, 1
  %a.bounds.982 = extractvalue {ptr, ptr} %fat.981, 1
  %a1.first.addr.983 = getelementptr inbounds i32, ptr %a.bounds.982, i32 0
  %a1.first.984 = load i32, ptr %a1.first.addr.983
  %a1.last.addr.985 = getelementptr inbounds i32, ptr %a.bounds.982, i32 1
  %a1.last.986 = load i32, ptr %a1.last.addr.985
  %a.data.987 = extractvalue {ptr, ptr} %fat.981, 0
  %t988 = sext i32 %a1.first.951 to i64
  %t989 = sext i32 %a1.last.953 to i64
  %t990 = sub i64 %t989, %t988
  %t991 = add i64 %t990, 1
  %t992 = icmp sgt i64 %t988, %t989
  %t993 = select i1 %t992, i64 0, i64 %t991
  %t994 = sext i32 %a1.first.957 to i64
  %t995 = sext i32 %a1.last.959 to i64
  %t996 = sub i64 %t995, %t994
  %t997 = add i64 %t996, 1
  %t998 = icmp sgt i64 %t994, %t995
  %t999 = select i1 %t998, i64 0, i64 %t997
  %t1000 = add i64 %t993, %t999
  %t1001 = sext i32 %a1.first.963 to i64
  %t1002 = sext i32 %a1.last.965 to i64
  %t1003 = sub i64 %t1002, %t1001
  %t1004 = add i64 %t1003, 1
  %t1005 = icmp sgt i64 %t1001, %t1002
  %t1006 = select i1 %t1005, i64 0, i64 %t1004
  %t1007 = add i64 %t1000, %t1006
  %t1008 = sext i32 %a1.first.969 to i64
  %t1009 = sext i32 %a1.last.971 to i64
  %t1010 = sub i64 %t1009, %t1008
  %t1011 = add i64 %t1010, 1
  %t1012 = icmp sgt i64 %t1008, %t1009
  %t1013 = select i1 %t1012, i64 0, i64 %t1011
  %t1014 = add i64 %t1007, %t1013
  %t1015 = sext i32 %a1.first.975 to i64
  %t1016 = sext i32 %a1.last.977 to i64
  %t1017 = sub i64 %t1016, %t1015
  %t1018 = add i64 %t1017, 1
  %t1019 = icmp sgt i64 %t1015, %t1016
  %t1020 = select i1 %t1019, i64 0, i64 %t1018
  %t1021 = add i64 %t1014, %t1020
  %t1022 = sext i32 %a1.first.984 to i64
  %t1023 = sext i32 %a1.last.986 to i64
  %t1024 = sub i64 %t1023, %t1022
  %t1025 = add i64 %t1024, 1
  %t1026 = icmp sgt i64 %t1022, %t1023
  %t1027 = select i1 %t1026, i64 0, i64 %t1025
  %t1028 = add i64 %t1021, %t1027
  %t1029 = icmp eq i64 %t993, 0
  %t1030 = select i1 %t1029, i32 %a1.first.957, i32 %a1.first.951  ; result low (null-left → right's low)
  %t1031 = icmp eq i64 %t1000, 0
  %t1032 = select i1 %t1031, i32 %a1.first.963, i32 %t1030  ; result low (null-left → right's low)
  %t1033 = icmp eq i64 %t1007, 0
  %t1034 = select i1 %t1033, i32 %a1.first.969, i32 %t1032  ; result low (null-left → right's low)
  %t1035 = icmp eq i64 %t1014, 0
  %t1036 = select i1 %t1035, i32 %a1.first.975, i32 %t1034  ; result low (null-left → right's low)
  %t1037 = icmp eq i64 %t1021, 0
  %t1038 = select i1 %t1037, i32 %a1.first.984, i32 %t1036  ; result low (null-left → right's low)
  %t1039 = sext i32 %t1038 to i64
  %t1040 = add i64 %t1039, %t1028
  %t1041 = sub i64 %t1040, 1  ; low + total_len - 1
  %t1042 = sext i32 %a1.last.986 to i64
  %t1043 = select i1 %t1037, i64 %t1042, i64 %t1041  ; result high (null-left → right's high)
  %t1044 = icmp ne i64 %t1028, 0
  %t1046 = sext i32 2147483647 to i64
  %t1047 = icmp sgt i64 %t1043, %t1046
  %t1048 = and i1 %t1047, %t1044  ; upper-bound check (non-null result)
  br i1 %t1048, label %L626, label %L627, !prof !0
L626:
  br label %L555  ; catenation result upper bound exceeds index subtype
L627:
  %a.block.bytes.1049 = add i64 %t1028, 8  ; bounds and elements together
  %a.bounds.1050 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1049)
  %a.data.1051 = getelementptr i8, ptr %a.bounds.1050, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1051, ptr %a.data.954, i64 %t993, i1 false)
  %t1052 = getelementptr i8, ptr %a.data.1051, i64 %t993
  call void @llvm.memcpy.p0.p0.i64(ptr %t1052, ptr %a.data.960, i64 %t999, i1 false)
  %t1053 = add i64 %t993, %t999  ; past operand 2
  %t1054 = getelementptr i8, ptr %a.data.1051, i64 %t1053
  call void @llvm.memcpy.p0.p0.i64(ptr %t1054, ptr %a.data.966, i64 %t1006, i1 false)
  %t1055 = add i64 %t1053, %t1006  ; past operand 3
  %t1056 = getelementptr i8, ptr %a.data.1051, i64 %t1055
  call void @llvm.memcpy.p0.p0.i64(ptr %t1056, ptr %a.data.972, i64 %t1013, i1 false)
  %t1057 = add i64 %t1055, %t1013  ; past operand 4
  %t1058 = getelementptr i8, ptr %a.data.1051, i64 %t1057
  call void @llvm.memcpy.p0.p0.i64(ptr %t1058, ptr %a.data.978, i64 %t1020, i1 false)
  %t1059 = add i64 %t1057, %t1020  ; past operand 5
  %t1060 = getelementptr i8, ptr %a.data.1051, i64 %t1059
  call void @llvm.memcpy.p0.p0.i64(ptr %t1060, ptr %a.data.987, i64 %t1027, i1 false)
  %t1061 = trunc i64 %t1043 to i32
  %a1.first.addr.1062 = getelementptr inbounds i32, ptr %a.bounds.1050, i32 0
  store i32 %t1038, ptr %a1.first.addr.1062
  %a1.last.addr.1063 = getelementptr inbounds i32, ptr %a.bounds.1050, i32 1
  store i32 %t1061, ptr %a1.last.addr.1063
  %fat.data.1064 = insertvalue {ptr, ptr} undef, ptr %a.data.1051, 0
  %fat.1065 = insertvalue {ptr, ptr} %fat.data.1064, ptr %a.bounds.1050, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12177, {ptr, ptr} %fat.1065)
  %ss.mark.held.1066 = load { ptr, i64, i64 }, ptr %ss.mark.438
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1066)  ; secondary stack master left
  br label %L583
  ; -- END IF
L583:
  br label %L580
L582:
  br label %L580
  ; -- END IF
L580:
  %ss.mark.held.1067 = load { ptr, i64, i64 }, ptr %ss.mark.282
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1067)  ; secondary stack master left
  %ss.mark.held.1068 = load { ptr, i64, i64 }, ptr %ss.mark.280
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1068)  ; secondary stack master left
  br label %L574
L574:
  %Entry_Index.at.last = icmp eq i32 %t279, %t276
  br i1 %Entry_Index.at.last, label %L575, label %L628  ; -> loop.exit / loop.inc
L628:
  %t1070 = add nsw i32 %t279, 1
  store i32 %t1070, ptr %entry_index_s12188
  br label %L573
L575:
  %ss.mark.held.1071 = load { ptr, i64, i64 }, ptr %ss.mark.16
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1071)  ; secondary stack master left
  %ss.mark.held.1072 = load { ptr, i64, i64 }, ptr %ss.mark.14
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1072)  ; secondary stack master left
  br label %L551
L551:
  %Index.at.last = icmp eq i32 %t13, %t10
  br i1 %Index.at.last, label %L552, label %L629  ; -> loop.exit / loop.inc
L629:
  %t1074 = add nsw i32 %t13, 1
  store i32 %t1074, ptr %index_s12183
  br label %L550
L552:
  %ss.mark.held.1075 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1075)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Braced (nested)
  ; [sparrow-metrics.adb:305:7]
; ============================================================
define internal {ptr, ptr} @braced_s12180(ptr %__parent_frame, {ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %set_s12181 = alloca {ptr, ptr}
  %extra_s12182 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %set_s12181
  store {ptr, ptr} %p1, ptr %extra_s12182
  ; [sparrow-metrics.adb:306:10]
  ; RETURN from Braced
  ; [sparrow-metrics.adb:306:10]
  ; IF expression (4 arm(s))
  ; -- condition of arm #1
  %t6 = load {ptr, ptr}, ptr %set_s12181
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
  %t19 = icmp eq i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check635
Landthen_check635:
  br i1 %t22, label %Landthen_right633, label %Landthen_done634
Landthen_right633:
  %t24 = load {ptr, ptr}, ptr %extra_s12182
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t30 = sext i32 %a1.first.27 to i64
  %t31 = sext i32 %a1.last.29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = add i32 0, 0
  %t38 = sext i32 %t36 to i64
  %t37 = icmp eq i64 %t35, %t38
  %t39 = zext i1 %t37 to i8
  %t40 = icmp ne i8 %t39, 0
  br label %Landthen_merge636
Landthen_merge636:
  br label %Landthen_done634
Landthen_done634:
  %t41 = phi i1 [ false, %Landthen_check635 ], [ %t40, %Landthen_merge636 ]
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L637, label %L638  ; IF expression condition
L637:
  %t44 = getelementptr [0 x i8], ptr @.str41, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd49, 1
  br label %L639
L639:
  br label %L632
L638:
  ; -- condition of arm #2
  %t48 = load {ptr, ptr}, ptr %set_s12181
  %a.bounds.49 = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  %t54 = sext i32 %a1.first.51 to i64
  %t55 = sext i32 %a1.last.53 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = add i32 0, 0
  %t62 = sext i32 %t60 to i64
  %t61 = icmp eq i64 %t59, %t62
  %t63 = zext i1 %t61 to i8
  %t64 = icmp ne i8 %t63, 0
  br i1 %t64, label %L640, label %L641  ; IF expression condition
L640:
  %t65 = getelementptr [1 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.66 = insertvalue {ptr, ptr} undef, ptr %t65, 0
  %fat.67 = insertvalue {ptr, ptr} %fat.data.66, ptr @.bnd50, 1
  %t68 = load {ptr, ptr}, ptr %extra_s12182
  %t69 = getelementptr [1 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.70 = insertvalue {ptr, ptr} undef, ptr %t69, 0
  %fat.71 = insertvalue {ptr, ptr} %fat.data.70, ptr @.bnd51, 1
  %a.bounds.72 = extractvalue {ptr, ptr} %fat.67, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.76 = load i32, ptr %a1.last.addr.75
  %a.data = extractvalue {ptr, ptr} %fat.67, 0
  %a.bounds.78 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %a.data.83 = extractvalue {ptr, ptr} %t68, 0
  %a.bounds.84 = extractvalue {ptr, ptr} %fat.71, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %a.data.89 = extractvalue {ptr, ptr} %fat.71, 0
  %t90 = sext i32 %a1.first.74 to i64
  %t91 = sext i32 %a1.last.76 to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %t96 = sext i32 %a1.first.80 to i64
  %t97 = sext i32 %a1.last.82 to i64
  %t98 = sub i64 %t97, %t96
  %t99 = add i64 %t98, 1
  %t100 = icmp sgt i64 %t96, %t97
  %t101 = select i1 %t100, i64 0, i64 %t99
  %t102 = add i64 %t95, %t101
  %t103 = sext i32 %a1.first.86 to i64
  %t104 = sext i32 %a1.last.88 to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %t109 = add i64 %t102, %t108
  %t110 = icmp eq i64 %t95, 0
  %t111 = select i1 %t110, i32 %a1.first.80, i32 %a1.first.74  ; result low (null-left → right's low)
  %t112 = icmp eq i64 %t102, 0
  %t113 = select i1 %t112, i32 %a1.first.86, i32 %t111  ; result low (null-left → right's low)
  %t114 = sext i32 %t113 to i64
  %t115 = add i64 %t114, %t109
  %t116 = sub i64 %t115, 1  ; low + total_len - 1
  %t117 = sext i32 %a1.last.88 to i64
  %t118 = select i1 %t112, i64 %t117, i64 %t116  ; result high (null-left → right's high)
  %t119 = icmp ne i64 %t109, 0
  %t121 = sext i32 2147483647 to i64
  %t122 = icmp sgt i64 %t118, %t121
  %t123 = and i1 %t122, %t119  ; upper-bound check (non-null result)
  br i1 %t123, label %L642, label %L643, !prof !0
L642:
  br label %L644
L644:
  %t124 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t124)  ; catenation result upper bound exceeds index subtype
  unreachable
L643:
  %a.block.bytes = add i64 %t109, 8  ; bounds and elements together
  %a.bounds.126 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.127 = getelementptr i8, ptr %a.bounds.126, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.127, ptr %a.data, i64 %t95, i1 false)
  %t128 = getelementptr i8, ptr %a.data.127, i64 %t95
  call void @llvm.memcpy.p0.p0.i64(ptr %t128, ptr %a.data.83, i64 %t101, i1 false)
  %t129 = add i64 %t95, %t101  ; past operand 2
  %t130 = getelementptr i8, ptr %a.data.127, i64 %t129
  call void @llvm.memcpy.p0.p0.i64(ptr %t130, ptr %a.data.89, i64 %t108, i1 false)
  %t131 = trunc i64 %t118 to i32
  %a1.first.addr.132 = getelementptr inbounds i32, ptr %a.bounds.126, i32 0
  store i32 %t113, ptr %a1.first.addr.132
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.126, i32 1
  store i32 %t131, ptr %a1.last.addr.133
  %fat.data.134 = insertvalue {ptr, ptr} undef, ptr %a.data.127, 0
  %fat.135 = insertvalue {ptr, ptr} %fat.data.134, ptr %a.bounds.126, 1
  br label %L645
L645:
  br label %L632
L641:
  ; -- condition of arm #3
  %t137 = load {ptr, ptr}, ptr %extra_s12182
  %a.bounds.138 = extractvalue {ptr, ptr} %t137, 1
  %a1.first.addr.139 = getelementptr inbounds i32, ptr %a.bounds.138, i32 0
  %a1.first.140 = load i32, ptr %a1.first.addr.139
  %a1.last.addr.141 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  %a1.last.142 = load i32, ptr %a1.last.addr.141
  %t143 = sext i32 %a1.first.140 to i64
  %t144 = sext i32 %a1.last.142 to i64
  %t145 = sub i64 %t144, %t143
  %t146 = add i64 %t145, 1
  %t147 = icmp sgt i64 %t143, %t144
  %t148 = select i1 %t147, i64 0, i64 %t146
  %t149 = add i32 0, 0
  %t151 = sext i32 %t149 to i64
  %t150 = icmp eq i64 %t148, %t151
  %t152 = zext i1 %t150 to i8
  %t153 = icmp ne i8 %t152, 0
  br i1 %t153, label %L646, label %L647  ; IF expression condition
L646:
  %t154 = getelementptr [1 x i8], ptr @.str44, i64 0, i64 0
  %fat.data.155 = insertvalue {ptr, ptr} undef, ptr %t154, 0
  %fat.156 = insertvalue {ptr, ptr} %fat.data.155, ptr @.bnd52, 1
  %t157 = load {ptr, ptr}, ptr %set_s12181
  %t158 = getelementptr [1 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd53, 1
  %a.bounds.161 = extractvalue {ptr, ptr} %fat.156, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %a1.last.addr.164 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  %a1.last.165 = load i32, ptr %a1.last.addr.164
  %a.data.166 = extractvalue {ptr, ptr} %fat.156, 0
  %a.bounds.167 = extractvalue {ptr, ptr} %t157, 1
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.169 = load i32, ptr %a1.first.addr.168
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.167, i32 1
  %a1.last.171 = load i32, ptr %a1.last.addr.170
  %a.data.172 = extractvalue {ptr, ptr} %t157, 0
  %a.bounds.173 = extractvalue {ptr, ptr} %fat.160, 1
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.175 = load i32, ptr %a1.first.addr.174
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %a.data.178 = extractvalue {ptr, ptr} %fat.160, 0
  %t179 = sext i32 %a1.first.163 to i64
  %t180 = sext i32 %a1.last.165 to i64
  %t181 = sub i64 %t180, %t179
  %t182 = add i64 %t181, 1
  %t183 = icmp sgt i64 %t179, %t180
  %t184 = select i1 %t183, i64 0, i64 %t182
  %t185 = sext i32 %a1.first.169 to i64
  %t186 = sext i32 %a1.last.171 to i64
  %t187 = sub i64 %t186, %t185
  %t188 = add i64 %t187, 1
  %t189 = icmp sgt i64 %t185, %t186
  %t190 = select i1 %t189, i64 0, i64 %t188
  %t191 = add i64 %t184, %t190
  %t192 = sext i32 %a1.first.175 to i64
  %t193 = sext i32 %a1.last.177 to i64
  %t194 = sub i64 %t193, %t192
  %t195 = add i64 %t194, 1
  %t196 = icmp sgt i64 %t192, %t193
  %t197 = select i1 %t196, i64 0, i64 %t195
  %t198 = add i64 %t191, %t197
  %t199 = icmp eq i64 %t184, 0
  %t200 = select i1 %t199, i32 %a1.first.169, i32 %a1.first.163  ; result low (null-left → right's low)
  %t201 = icmp eq i64 %t191, 0
  %t202 = select i1 %t201, i32 %a1.first.175, i32 %t200  ; result low (null-left → right's low)
  %t203 = sext i32 %t202 to i64
  %t204 = add i64 %t203, %t198
  %t205 = sub i64 %t204, 1  ; low + total_len - 1
  %t206 = sext i32 %a1.last.177 to i64
  %t207 = select i1 %t201, i64 %t206, i64 %t205  ; result high (null-left → right's high)
  %t208 = icmp ne i64 %t198, 0
  %t210 = sext i32 2147483647 to i64
  %t211 = icmp sgt i64 %t207, %t210
  %t212 = and i1 %t211, %t208  ; upper-bound check (non-null result)
  br i1 %t212, label %L648, label %L649, !prof !0
L648:
  br label %L644  ; catenation result upper bound exceeds index subtype
L649:
  %a.block.bytes.213 = add i64 %t198, 8  ; bounds and elements together
  %a.bounds.214 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.213)
  %a.data.215 = getelementptr i8, ptr %a.bounds.214, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.215, ptr %a.data.166, i64 %t184, i1 false)
  %t216 = getelementptr i8, ptr %a.data.215, i64 %t184
  call void @llvm.memcpy.p0.p0.i64(ptr %t216, ptr %a.data.172, i64 %t190, i1 false)
  %t217 = add i64 %t184, %t190  ; past operand 2
  %t218 = getelementptr i8, ptr %a.data.215, i64 %t217
  call void @llvm.memcpy.p0.p0.i64(ptr %t218, ptr %a.data.178, i64 %t197, i1 false)
  %t219 = trunc i64 %t207 to i32
  %a1.first.addr.220 = getelementptr inbounds i32, ptr %a.bounds.214, i32 0
  store i32 %t202, ptr %a1.first.addr.220
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.214, i32 1
  store i32 %t219, ptr %a1.last.addr.221
  %fat.data.222 = insertvalue {ptr, ptr} undef, ptr %a.data.215, 0
  %fat.223 = insertvalue {ptr, ptr} %fat.data.222, ptr %a.bounds.214, 1
  br label %L650
L650:
  br label %L632
L647:
  %t224 = getelementptr [1 x i8], ptr @.str46, i64 0, i64 0
  %fat.data.225 = insertvalue {ptr, ptr} undef, ptr %t224, 0
  %fat.226 = insertvalue {ptr, ptr} %fat.data.225, ptr @.bnd54, 1
  %t227 = load {ptr, ptr}, ptr %set_s12181
  %t228 = getelementptr [1 x i8], ptr @.str47, i64 0, i64 0
  %fat.data.229 = insertvalue {ptr, ptr} undef, ptr %t228, 0
  %fat.230 = insertvalue {ptr, ptr} %fat.data.229, ptr @.bnd55, 1
  %t231 = load {ptr, ptr}, ptr %extra_s12182
  %t232 = getelementptr [1 x i8], ptr @.str48, i64 0, i64 0
  %fat.data.233 = insertvalue {ptr, ptr} undef, ptr %t232, 0
  %fat.234 = insertvalue {ptr, ptr} %fat.data.233, ptr @.bnd56, 1
  %a.bounds.235 = extractvalue {ptr, ptr} %fat.226, 1
  %a1.first.addr.236 = getelementptr inbounds i32, ptr %a.bounds.235, i32 0
  %a1.first.237 = load i32, ptr %a1.first.addr.236
  %a1.last.addr.238 = getelementptr inbounds i32, ptr %a.bounds.235, i32 1
  %a1.last.239 = load i32, ptr %a1.last.addr.238
  %a.data.240 = extractvalue {ptr, ptr} %fat.226, 0
  %a.bounds.241 = extractvalue {ptr, ptr} %t227, 1
  %a1.first.addr.242 = getelementptr inbounds i32, ptr %a.bounds.241, i32 0
  %a1.first.243 = load i32, ptr %a1.first.addr.242
  %a1.last.addr.244 = getelementptr inbounds i32, ptr %a.bounds.241, i32 1
  %a1.last.245 = load i32, ptr %a1.last.addr.244
  %a.data.246 = extractvalue {ptr, ptr} %t227, 0
  %a.bounds.247 = extractvalue {ptr, ptr} %fat.230, 1
  %a1.first.addr.248 = getelementptr inbounds i32, ptr %a.bounds.247, i32 0
  %a1.first.249 = load i32, ptr %a1.first.addr.248
  %a1.last.addr.250 = getelementptr inbounds i32, ptr %a.bounds.247, i32 1
  %a1.last.251 = load i32, ptr %a1.last.addr.250
  %a.data.252 = extractvalue {ptr, ptr} %fat.230, 0
  %a.bounds.253 = extractvalue {ptr, ptr} %t231, 1
  %a1.first.addr.254 = getelementptr inbounds i32, ptr %a.bounds.253, i32 0
  %a1.first.255 = load i32, ptr %a1.first.addr.254
  %a1.last.addr.256 = getelementptr inbounds i32, ptr %a.bounds.253, i32 1
  %a1.last.257 = load i32, ptr %a1.last.addr.256
  %a.data.258 = extractvalue {ptr, ptr} %t231, 0
  %a.bounds.259 = extractvalue {ptr, ptr} %fat.234, 1
  %a1.first.addr.260 = getelementptr inbounds i32, ptr %a.bounds.259, i32 0
  %a1.first.261 = load i32, ptr %a1.first.addr.260
  %a1.last.addr.262 = getelementptr inbounds i32, ptr %a.bounds.259, i32 1
  %a1.last.263 = load i32, ptr %a1.last.addr.262
  %a.data.264 = extractvalue {ptr, ptr} %fat.234, 0
  %t265 = sext i32 %a1.first.237 to i64
  %t266 = sext i32 %a1.last.239 to i64
  %t267 = sub i64 %t266, %t265
  %t268 = add i64 %t267, 1
  %t269 = icmp sgt i64 %t265, %t266
  %t270 = select i1 %t269, i64 0, i64 %t268
  %t271 = sext i32 %a1.first.243 to i64
  %t272 = sext i32 %a1.last.245 to i64
  %t273 = sub i64 %t272, %t271
  %t274 = add i64 %t273, 1
  %t275 = icmp sgt i64 %t271, %t272
  %t276 = select i1 %t275, i64 0, i64 %t274
  %t277 = add i64 %t270, %t276
  %t278 = sext i32 %a1.first.249 to i64
  %t279 = sext i32 %a1.last.251 to i64
  %t280 = sub i64 %t279, %t278
  %t281 = add i64 %t280, 1
  %t282 = icmp sgt i64 %t278, %t279
  %t283 = select i1 %t282, i64 0, i64 %t281
  %t284 = add i64 %t277, %t283
  %t285 = sext i32 %a1.first.255 to i64
  %t286 = sext i32 %a1.last.257 to i64
  %t287 = sub i64 %t286, %t285
  %t288 = add i64 %t287, 1
  %t289 = icmp sgt i64 %t285, %t286
  %t290 = select i1 %t289, i64 0, i64 %t288
  %t291 = add i64 %t284, %t290
  %t292 = sext i32 %a1.first.261 to i64
  %t293 = sext i32 %a1.last.263 to i64
  %t294 = sub i64 %t293, %t292
  %t295 = add i64 %t294, 1
  %t296 = icmp sgt i64 %t292, %t293
  %t297 = select i1 %t296, i64 0, i64 %t295
  %t298 = add i64 %t291, %t297
  %t299 = icmp eq i64 %t270, 0
  %t300 = select i1 %t299, i32 %a1.first.243, i32 %a1.first.237  ; result low (null-left → right's low)
  %t301 = icmp eq i64 %t277, 0
  %t302 = select i1 %t301, i32 %a1.first.249, i32 %t300  ; result low (null-left → right's low)
  %t303 = icmp eq i64 %t284, 0
  %t304 = select i1 %t303, i32 %a1.first.255, i32 %t302  ; result low (null-left → right's low)
  %t305 = icmp eq i64 %t291, 0
  %t306 = select i1 %t305, i32 %a1.first.261, i32 %t304  ; result low (null-left → right's low)
  %t307 = sext i32 %t306 to i64
  %t308 = add i64 %t307, %t298
  %t309 = sub i64 %t308, 1  ; low + total_len - 1
  %t310 = sext i32 %a1.last.263 to i64
  %t311 = select i1 %t305, i64 %t310, i64 %t309  ; result high (null-left → right's high)
  %t312 = icmp ne i64 %t298, 0
  %t314 = sext i32 2147483647 to i64
  %t315 = icmp sgt i64 %t311, %t314
  %t316 = and i1 %t315, %t312  ; upper-bound check (non-null result)
  br i1 %t316, label %L651, label %L652, !prof !0
L651:
  br label %L644  ; catenation result upper bound exceeds index subtype
L652:
  %a.block.bytes.317 = add i64 %t298, 8  ; bounds and elements together
  %a.bounds.318 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.317)
  %a.data.319 = getelementptr i8, ptr %a.bounds.318, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.319, ptr %a.data.240, i64 %t270, i1 false)
  %t320 = getelementptr i8, ptr %a.data.319, i64 %t270
  call void @llvm.memcpy.p0.p0.i64(ptr %t320, ptr %a.data.246, i64 %t276, i1 false)
  %t321 = add i64 %t270, %t276  ; past operand 2
  %t322 = getelementptr i8, ptr %a.data.319, i64 %t321
  call void @llvm.memcpy.p0.p0.i64(ptr %t322, ptr %a.data.252, i64 %t283, i1 false)
  %t323 = add i64 %t321, %t283  ; past operand 3
  %t324 = getelementptr i8, ptr %a.data.319, i64 %t323
  call void @llvm.memcpy.p0.p0.i64(ptr %t324, ptr %a.data.258, i64 %t290, i1 false)
  %t325 = add i64 %t323, %t290  ; past operand 4
  %t326 = getelementptr i8, ptr %a.data.319, i64 %t325
  call void @llvm.memcpy.p0.p0.i64(ptr %t326, ptr %a.data.264, i64 %t297, i1 false)
  %t327 = trunc i64 %t311 to i32
  %a1.first.addr.328 = getelementptr inbounds i32, ptr %a.bounds.318, i32 0
  store i32 %t306, ptr %a1.first.addr.328
  %a1.last.addr.329 = getelementptr inbounds i32, ptr %a.bounds.318, i32 1
  store i32 %t327, ptr %a1.last.addr.329
  %fat.data.330 = insertvalue {ptr, ptr} undef, ptr %a.data.319, 0
  %fat.331 = insertvalue {ptr, ptr} %fat.data.330, ptr %a.bounds.318, 1
  br label %L653
L653:
  br label %L632
L632:
  %t332 = phi {ptr, ptr} [ %fat, %L639 ], [ %fat.135, %L645 ], [ %fat.223, %L650 ], [ %fat.331, %L653 ]
  %a.data.333 = extractvalue {ptr, ptr} %t332, 0
  %a.bounds.334 = extractvalue {ptr, ptr} %t332, 1
  %a1.first.addr.335 = getelementptr inbounds i32, ptr %a.bounds.334, i32 0
  %a1.first.336 = load i32, ptr %a1.first.addr.335
  %a1.last.addr.337 = getelementptr inbounds i32, ptr %a.bounds.334, i32 1
  %a1.last.338 = load i32, ptr %a1.last.addr.337
  %t339 = sext i32 %a1.first.336 to i64
  %t340 = sext i32 %a1.last.338 to i64
  %t341 = sub i64 %t340, %t339
  %t342 = add i64 %t341, 1
  %t343 = icmp sgt i64 %t339, %t340
  %t344 = select i1 %t343, i64 0, i64 %t342
  %t345 = mul i64 %t344, 1
  %a.block.bytes.346 = add i64 %t345, 8  ; bounds and elements together
  %a.bounds.347 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.346)
  %a.data.348 = getelementptr i8, ptr %a.bounds.347, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.347, ptr %a.bounds.334, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.348, ptr %a.data.333, i64 %t345, i1 false)
  %fat.data.349 = insertvalue {ptr, ptr} undef, ptr %a.data.348, 0
  %fat.350 = insertvalue {ptr, ptr} %fat.data.349, ptr %a.bounds.347, 1
  ret {ptr, ptr} %fat.350
}


; Package body elaboration
define void @sparrow__metrics___elab() {
entry:
  %t6 = alloca [11 x double]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t88 = alloca i64  ; element index
  %t104 = alloca i64  ; element index
  ; elaborate Latency_Bounds
  %t5 = getelementptr i8, ptr @sparrow__metrics__latency_bounds.data, i64 0
  %t8 = getelementptr double, ptr %t6, i32 0
  store double 0x3F747AE147AE147B, ptr %t8
  %t10 = getelementptr double, ptr %t6, i32 1
  store double 0x3F847AE147AE147B, ptr %t10
  %t12 = getelementptr double, ptr %t6, i32 2
  store double 0x3F9999999999999A, ptr %t12
  %t14 = getelementptr double, ptr %t6, i32 3
  store double 0x3FA999999999999A, ptr %t14
  %t16 = getelementptr double, ptr %t6, i32 4
  store double 0x3FB999999999999A, ptr %t16
  %t18 = getelementptr double, ptr %t6, i32 5
  store double 0x3FD0000000000000, ptr %t18
  %t20 = getelementptr double, ptr %t6, i32 6
  store double 0x3FE0000000000000, ptr %t20
  %t22 = getelementptr double, ptr %t6, i32 7
  store double 0x3FF0000000000000, ptr %t22
  %t24 = getelementptr double, ptr %t6, i32 8
  store double 0x4004000000000000, ptr %t24
  %t26 = getelementptr double, ptr %t6, i32 9
  store double 0x4014000000000000, ptr %t26
  %t28 = getelementptr double, ptr %t6, i32 10
  store double 0x4024000000000000, ptr %t28
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 11, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.40
  %t42 = sext i32 %a1.first to i64
  %t43 = sext i32 %a1.last to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %t48 = icmp slt i64 %t47, 0
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = mul i64 %t49, 8  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %t5, ptr %a.data, i64 %t50, i1 false)
  ; elaborate No_Counter
  %t52 = getelementptr i8, ptr @sparrow__metrics__no_counter, i64 0
  %t53 = getelementptr i8, ptr %t52, i64 0  ; field
  %t54 = add i32 0, 0
  %t57 = icmp sge i32 %t54, 0
  %t58 = icmp sle i32 %t54, 32768
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L657, label %L656, !prof !1
L656:
  br label %L658
L658:
  %t60 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t60)  ; bound check
  unreachable
L657:
  store i32 %t54, ptr %t53
  ; elaborate No_Gauge
  %t62 = getelementptr i8, ptr @sparrow__metrics__no_gauge, i64 0
  %t63 = getelementptr i8, ptr %t62, i64 0  ; field
  %t64 = add i32 0, 0
  %t67 = icmp sge i32 %t64, 0
  %t68 = icmp sle i32 %t64, 32768
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L660, label %L659, !prof !1
L659:
  br label %L658  ; bound check
L660:
  store i32 %t64, ptr %t63
  ; elaborate No_Histogram
  %t71 = getelementptr i8, ptr @sparrow__metrics__no_histogram, i64 0
  %t72 = getelementptr i8, ptr %t71, i64 0  ; field
  %t73 = add i32 0, 0
  %t76 = icmp sge i32 %t73, 0
  %t77 = icmp sle i32 %t73, 32768
  %t78 = and i1 %t76, %t77
  br i1 %t78, label %L662, label %L661, !prof !1
L661:
  br label %L658  ; bound check
L662:
  store i32 %t73, ptr %t72
  %t79 = getelementptr i8, ptr %t71, i64 4  ; field
  %t80 = add i32 0, 0
  %t83 = icmp sge i32 %t80, 0
  %t84 = icmp sle i32 %t80, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L664, label %L663, !prof !1
L663:
  br label %L658  ; bound check
L664:
  store i32 %t80, ptr %t79
  ; elaborate Families
  %t86 = getelementptr i8, ptr @sparrow__metrics__families, i64 0
  %t90 = icmp uge i64 0, 256
  br i1 %t90, label %L668, label %L665, !prof !5  ; -> loop.exit / loop.init
L665:
  store i64 0, ptr %t88
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L666
L666:
  %t92 = load i64, ptr %t88
  %t93 = mul i64 %t92, 49
  %t94 = getelementptr i8, ptr %t86, i64 %t93
  %t96 = getelementptr i8, ptr %t94, i64 32  ; Kind default
  store i8 0, ptr %t96
  %t97 = getelementptr i8, ptr %t94, i64 0  ; Name
  store {ptr, ptr} zeroinitializer, ptr %t97  ; access default = null
  %t98 = getelementptr i8, ptr %t94, i64 16  ; Help
  store {ptr, ptr} zeroinitializer, ptr %t98  ; access default = null
  %t99 = getelementptr i8, ptr %t94, i64 33  ; Bounds
  store {ptr, ptr} zeroinitializer, ptr %t99  ; access default = null
  br label %L667
L667:
  %t100 = add nuw i64 %t92, 1
  store i64 %t100, ptr %t88
  %t101 = icmp ult i64 %t100, 256
  br i1 %t101, label %L666, label %L668
L668:
  ; elaborate Series_Table
  %t102 = getelementptr i8, ptr @sparrow__metrics__series_table, i64 0
  %t106 = icmp uge i64 0, 4096
  br i1 %t106, label %L672, label %L669, !prof !5  ; -> loop.exit / loop.init
L669:
  store i64 0, ptr %t104
  %iteration.mark.107 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L670
L670:
  %t108 = load i64, ptr %t104
  %t109 = mul i64 %t108, 24
  %t110 = getelementptr i8, ptr %t102, i64 %t109
  %t111 = add i32 0, 1
  %t114 = icmp sge i32 %t111, 1
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L674, label %L673, !prof !1
L673:
  br label %L658  ; bound check
L674:
  %t117 = getelementptr i8, ptr %t110, i64 0  ; Family default
  store i32 %t111, ptr %t117
  %t118 = add i32 0, 1
  %t121 = icmp sge i32 %t118, 1
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L676, label %L675, !prof !1
L675:
  br label %L658  ; bound check
L676:
  %t124 = getelementptr i8, ptr %t110, i64 20  ; First default
  store i32 %t118, ptr %t124
  %t125 = getelementptr i8, ptr %t110, i64 4  ; Set
  store {ptr, ptr} zeroinitializer, ptr %t125  ; access default = null
  br label %L671
L671:
  %t126 = add nuw i64 %t108, 1
  store i64 %t126, ptr %t104
  %t127 = icmp ult i64 %t126, 4096
  br i1 %t127, label %L670, label %L672
L672:
  ; elaborate Cells
  %t129 = getelementptr i8, ptr @sparrow__metrics__cells, i64 0
  call void @llvm.memset.p0.i64(ptr %t129, i8 0, i64 262144, i1 false)  ; aggregate components 0 .. 32767
  store i1 true, ptr @sparrow__metrics__label_s3370258454.elab  ; Label body elaborated
  store i1 true, ptr @sparrow__metrics___26_s4100564902.elab  ; & body elaborated
  ; elaborate Registry
  %t130 = getelementptr i8, ptr @sparrow__metrics__registry, i64 0
  call void @__ada_prot_init(ptr %t130, ptr null, ptr null)
  store i1 true, ptr @sparrow__metrics__registry__find_or_add_s2308362402.elab  ; Find_Or_Add body elaborated
  store i1 true, ptr @sparrow__metrics__new_counter_s3888113420.elab  ; New_Counter body elaborated
  store i1 true, ptr @sparrow__metrics__add_s3350884508.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__metrics__value_s2204764152.elab  ; Value body elaborated
  store i1 true, ptr @sparrow__metrics__new_gauge_s4070558539.elab  ; New_Gauge body elaborated
  store i1 true, ptr @sparrow__metrics__set_s3663832579.elab  ; Set body elaborated
  store i1 true, ptr @sparrow__metrics__add_s3663832579.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__metrics__value_s2719050921.elab  ; Value body elaborated
  store i1 true, ptr @sparrow__metrics__new_histogram_s2386800926.elab  ; New_Histogram body elaborated
  store i1 true, ptr @sparrow__metrics__observe_s2889034727.elab  ; Observe body elaborated
  store i1 true, ptr @sparrow__metrics__observe_s3896845488.elab  ; Observe body elaborated
  store i1 true, ptr @sparrow__metrics__count_s3734066730.elab  ; Count body elaborated
  store i1 true, ptr @sparrow__metrics__write_text_s2642611327.elab  ; Write_Text body elaborated
  store i1 true, ptr @sparrow__metrics.elab  ; Metrics body elaborated
  ret void
}


; String constants
@sparrow__metrics.elab = linkonce_odr global i1 false
@sparrow__metrics__label_s3370258454.elab = linkonce_odr global i1 false
@sparrow__metrics___26_s4100564902.elab = linkonce_odr global i1 false
@sparrow__metrics__new_counter_s3888113420.elab = linkonce_odr global i1 false
@sparrow__metrics__add_s3350884508.elab = linkonce_odr global i1 false
@sparrow__metrics__value_s2204764152.elab = linkonce_odr global i1 false
@sparrow__metrics__new_gauge_s4070558539.elab = linkonce_odr global i1 false
@sparrow__metrics__set_s3663832579.elab = linkonce_odr global i1 false
@sparrow__metrics__add_s3663832579.elab = linkonce_odr global i1 false
@sparrow__metrics__value_s2719050921.elab = linkonce_odr global i1 false
@sparrow__metrics__new_histogram_s2386800926.elab = linkonce_odr global i1 false
@sparrow__metrics__observe_s2889034727.elab = linkonce_odr global i1 false
@sparrow__metrics__observe_s3896845488.elab = linkonce_odr global i1 false
@sparrow__metrics__count_s3734066730.elab = linkonce_odr global i1 false
@sparrow__metrics__write_text_s2642611327.elab = linkonce_odr global i1 false
@sparrow__metrics__valid_name_s3688185763.elab = linkonce_odr global i1 false
@allowed_s12092.elab = linkonce_odr global i1 false
@sparrow__metrics__escaped_s2889411810.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str1 = private unnamed_addr constant [2 x i8] c"\5Cn", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [2 x i8] c"le", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [12 x i8] c"label name \22", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [1 x i8] c"\22", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [2 x i8] c"=\22", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [1 x i8] c"\22", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [1 x i8] c",", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__metrics__same_s4074511686.elab = linkonce_odr global i1 false
@sparrow__metrics__registry__find_or_add_s2308362402.elab = linkonce_odr global i1 false
@.str8 = private unnamed_addr constant [9 x i8] c"more than", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [13 x i8] c" metric names", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@__ada_pool.sparrow__buffers__ptr_str = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__buffers__ptr_str
@__ada_pool.sparrow__metrics__bounds_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__metrics__bounds_access
@.str10 = private unnamed_addr constant [46 x i8] c" is declared already as another kind of metric", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 46]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [38 x i8] c" is declared already with other bounds", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 38]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [12 x i8] c"no room for ", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [33 x i8] c" (see Sparrow.Metrics.Max_Series)", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 33]  ; static bounds for 1 dims
@sparrow__metrics__declare_series_s3909651240.elab = linkonce_odr global i1 false
@.str14 = private unnamed_addr constant [13 x i8] c"metric name \22", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [1 x i8] c"\22", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [26 x i8] c": bounds must be ascending", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 26]  ; static bounds for 1 dims
@sparrow__metrics__whole_image_s3903280918.elab = linkonce_odr global i1 false
@sparrow__metrics__decimal_image_s3903280918.elab = linkonce_odr global i1 false
@.str17 = private unnamed_addr constant [1 x i8] c"-", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__metrics__bound_image_s3926257781.elab = linkonce_odr global i1 false
@braced_s12180.elab = linkonce_odr global i1 false
@.str21 = private unnamed_addr constant [7 x i8] c"# HELP ", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [1 x i8] c" ", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [7 x i8] c"# TYPE ", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [1 x i8] c" ", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [7 x i8] c"counter", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [5 x i8] c"gauge", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [9 x i8] c"histogram", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [1 x i8] c" ", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [7 x i8] c"_bucket", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [4 x i8] c"le=\22", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [4 x i8] c"+Inf", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [1 x i8] c"\22", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [1 x i8] c" ", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [4 x i8] c"_sum", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [1 x i8] c" ", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [6 x i8] c"_count", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [1 x i8] c" ", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [1 x i8] c"{", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [1 x i8] c"}", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str44 = private unnamed_addr constant [1 x i8] c"{", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [1 x i8] c"}", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str46 = private unnamed_addr constant [1 x i8] c"{", align 2
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str47 = private unnamed_addr constant [1 x i8] c",", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [1 x i8] c"}", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L1068, label %L1067, !prof !1  ; stack extent probe
L1067:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1068
L1068:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1070, label %L1069, !prof !1
L1069:
  br label %L1071
L1071:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1070:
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
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i8 0, i8 2}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i8 0, i8 3}
