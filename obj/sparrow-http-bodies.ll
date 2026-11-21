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
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"
@__exc.sparrow__http__bodies__body_error = linkonce_odr constant [31 x i8] c"SPARROW.HTTP.BODIES.BODY_ERROR\00"



; External Ada subprogram declarations
declare void @sparrow__buffers__free_s2370060905(ptr nonnull)
declare void @sparrow__buffers__free_s3262354864(ptr nonnull)
declare void @sparrow__buffers__allocate_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__extend_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__truncate_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__consume_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)
declare void @sparrow__buffers__append_integer_s3022890010(ptr nonnull dereferenceable(21), i64)
declare void @sparrow__buffers__append_big_endian_s4261311799(ptr nonnull dereferenceable(21), i16)
declare void @sparrow__buffers__append_big_endian_s3926105193(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__append_big_endian_s4262150442(ptr nonnull dereferenceable(21), i64)
declare void @sparrow__buffers__overwrite_big_endian_s3486034610(ptr nonnull dereferenceable(21), i32, i32)
declare void @sparrow__http__delivery__free_s3915727076(ptr nonnull dereferenceable(8))
declare i128 @sparrow__http__delivery__id_of_s3130228604(ptr nonnull readonly dereferenceable(1894))
declare void @sparrow__http__delivery__mailbox__push_s3915727076(ptr, ptr nonnull dereferenceable(8))
declare void @sparrow__http__delivery__mailbox__take_all_s3915727076(ptr, ptr nonnull dereferenceable(8))
declare {ptr, ptr} @sparrow__http__delivery__new_mailboxes_s2575955394(i32)
@sparrow__http__delivery__mailboxes = external global {ptr, ptr}
@sparrow__http__delivery__wakers = external global {ptr, ptr}
declare void @sparrow__http__delivery__post_s3915727076(ptr nonnull dereferenceable(8))
@sparrow__http__delivery__live = external global {ptr, ptr}
declare i8 @sparrow__http__delivery__is_live_s3565073231(ptr nonnull readonly dereferenceable(16))
@sparrow__http__delivery__endpoints = external global ptr
@sparrow__http__delivery__endpoint_total = external global i32
declare i32 @sparrow__http__delivery__register_s3408081469(ptr nonnull readonly dereferenceable(45))
@sparrow__http__delivery__client_closed = external global i16
declare void @sparrow__http__delivery__body_pipe__open_s3593564459(ptr, i32, i32)
declare void @sparrow__http__delivery__body_pipe__put_s3758170256(ptr, {ptr, ptr}, ptr nonnull dereferenceable(4))
declare void @sparrow__http__delivery__body_pipe__finish_s3825267641(ptr)
declare void @sparrow__http__delivery__body_pipe__break_s3150650146(ptr, i16)
declare ptr @sparrow__http__delivery__new_pipe_s2246348565()
@sparrow__http__delivery__lanes = external global {ptr, ptr}
declare i32 @sparrow__http__delivery__lane_of_s3523142677(ptr nonnull readonly dereferenceable(16))
@sparrow__http__delivery__pipes = external global {ptr, ptr}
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
; PROCEDURE Read
  ; [sparrow-http-bodies.adb:7:4]
; ============================================================
define void @sparrow__http__bodies__read_s2377032100(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias %p1, ptr nonnull noalias dereferenceable(4) %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %id_s12640 = alloca [16 x i8], align 8  ; record type
  %t10 = alloca i128, align 8  ; the result came back as a value
  %pipe_s12641 = alloca ptr, align 8
  %state_s12642 = alloca i8
  %status_s12643 = alloca i16
  %wanted_more_s12644 = alloca i8, align 4
  %place_s12645 = alloca i32
  %t256 = alloca [7 x i64]  ; entry call parameters
  %t268 = alloca {ptr, ptr}  ; by-ref fat ptr for entry arg
  %item_s12646 = alloca ptr, align 8
  %t389 = alloca [45 x i8]  ; array aggregate
  %t483 = alloca i64  ; element index
  %t555 = alloca i64  ; element index
  %t562 = alloca [32 x i8]  ; array aggregate
  %t695 = alloca ptr  ; copy-in/copy-out temp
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
  %request_s12637 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12638 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %last_s12639 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-bodies.adb:8:7]
  ; CONST Id : ptr
  ; apply Connection (function)
  %t9 = call i128 @sparrow__http__requests__connection_s3804695972(ptr %request_s12637)
  store i128 %t9, ptr %t10, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %id_s12640, ptr %t10, i64 16, i1 false)
  ; [sparrow-http-bodies.adb:9:7]
  ; VAR Pipe : ptr
  store ptr null, ptr %pipe_s12641  ; default null
  ; [sparrow-http-bodies.adb:10:7]
  ; VAR State : i8
  ; [sparrow-http-bodies.adb:11:7]
  ; VAR Status : i16
  ; [sparrow-http-bodies.adb:12:7]
  ; VAR Wanted_More : i8
  ; [sparrow-http-bodies.adb:14:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Body_Streamed (function)
  %t13 = call i8 @sparrow__http__requests__body_streamed_s3092824268(ptr %request_s12637)
  %t15 = icmp ne i8 %t13, 0
  %t16 = xor i1 %t15, 1
  %t14 = zext i1 %t16 to i8
  %t17 = icmp ne i8 %t14, 0
  br i1 %t17, label %L4, label %L5  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L4:
  ; [sparrow-http-bodies.adb:15:10]
  ; RAISE program_error
  %t18 = getelementptr [68 x i8], ptr @.str1, i64 0, i64 0
  store ptr %t18, ptr @__pending_detail  ; the next raise's message
  %t19 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t19)  ; raise statement
  unreachable
L5:
  br label %L3
  ; -- END IF
L3:
  ; [sparrow-http-bodies.adb:17:7]
  ; IF statement
  ; -- evaluate condition
  %t21 = getelementptr i8, ptr %id_s12640, i64 12  ; field
  %t22 = load i32, ptr %t21  ; .Stream
  %t23 = add i32 0, 0
  %t24 = icmp ne i32 %t22, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L7, label %L8  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L7:
  ; [sparrow-http-bodies.adb:18:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-bodies.adb:19:13]
  ; CONST Place : i32
  ; apply Lane_Of (function)
  %t28 = call i32 @sparrow__http__delivery__lane_of_s3523142677(ptr %id_s12640)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t28, ptr %place_s12645
  ; [sparrow-http-bodies.adb:21:13]
  ; IF statement
  ; -- evaluate condition
  %t29 = load i32, ptr %place_s12645, !range !7
  %t30 = add i32 0, 0
  %t31 = icmp ne i32 %t29, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L10, label %L11  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L10:
  ; [sparrow-http-bodies.adb:22:16]
  ; ASSIGN Pipe :=
  ; apply Lanes (symbol)
  %t34 = load {ptr, ptr}, ptr @sparrow__http__delivery__lanes
  %a.data = extractvalue {ptr, ptr} %t34, 0
  %a.bounds = extractvalue {ptr, ptr} %t34, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t41 = icmp eq ptr %a.data, null
  br i1 %t41, label %L12, label %L13, !prof !0
L12:
  br label %L14
L14:
  %t42 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t42)  ; access check (null dereference)
  unreachable
L13:
  %t44 = getelementptr i8, ptr %id_s12640, i64 0  ; field
  %t45 = load i32, ptr %t44  ; .Reactor
  %a.last = sext i32 %t45 to i64
  %t47 = sext i32 %a1.first to i64
  %t48 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t47  ; index - first
  %t50 = sub i64 %t48, %t47
  %t51 = add i64 %t50, 1
  %t52 = icmp slt i64 %t51, 1
  %index.room = select i1 %t52, i64 0, i64 %t51  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L15, label %L16, !prof !0
L15:
  br label %L14  ; index check failed
L16:
  %t55 = sext i32 %t45 to i64
  %t56 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t55, %t56  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds {ptr, ptr}, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load {ptr, ptr}, ptr %a.elt.addr  ; A (I)
  %a.data.60 = extractvalue {ptr, ptr} %a.elt, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %a.elt, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = icmp eq ptr %a.data.60, null
  br i1 %t66, label %L17, label %L18, !prof !0
L17:
  br label %L14  ; access check (null dereference)
L18:
  %t68 = getelementptr i8, ptr %id_s12640, i64 4  ; field
  %t69 = load i32, ptr %t68  ; .Slot
  %a.last.70 = sext i32 %t69 to i64
  %t71 = sext i32 %a1.first.63 to i64
  %t72 = sext i32 %a1.last.65 to i64
  %index.offset.73 = sub i64 %a.last.70, %t71  ; index - first
  %t74 = sub i64 %t72, %t71
  %t75 = add i64 %t74, 1
  %t76 = icmp slt i64 %t75, 1
  %index.room.77 = select i1 %t76, i64 0, i64 %t75  ; the elements
  %index.outside.78 = icmp uge i64 %index.offset.73, %index.room.77
  br i1 %index.outside.78, label %L19, label %L20, !prof !0
L19:
  br label %L14  ; index check failed
L20:
  %t79 = sext i32 %t69 to i64
  %t80 = sext i32 %a1.first.63 to i64
  %elt.offset.81 = sub nsw i64 %t79, %t80  ; index - A'FIRST
  %a.elt.addr.82 = getelementptr inbounds ptr, ptr %a.data.60, i64 %elt.offset.81  ; &A (I)
  %a.elt.83 = load atomic volatile ptr, ptr %a.elt.addr.82 seq_cst, align 8  ; A (I)
  %t84 = icmp eq ptr %a.elt.83, null
  br i1 %t84, label %L21, label %L22, !prof !0
L21:
  br label %L14  ; access check (null dereference)
L22:
  %t85 = getelementptr i8, ptr %a.elt.83, i64 400  ; field
  %t86 = load i32, ptr %place_s12645, !range !7
  %index.below.first = icmp slt i32 %t86, 1
  %index.above.last = icmp sgt i32 %t86, 100
  %t89 = or i1 %index.below.first, %index.above.last
  br i1 %t89, label %L23, label %L24, !prof !0
L23:
  br label %L14  ; index check failed
L24:
  %t90 = zext i32 %t86 to i64
  %elt.offset.91 = sub nsw i64 %t90, 1  ; index - A'FIRST
  %a.elt.addr.92 = getelementptr inbounds ptr, ptr %t85, i64 %elt.offset.91  ; &A (I)
  %a.elt.93 = load atomic volatile ptr, ptr %a.elt.addr.92 seq_cst, align 8  ; A (I)
  store ptr %a.elt.93, ptr %pipe_s12641  ; assignment
  br label %L9
L11:
  br label %L9
  ; -- END IF
L9:
  br label %L6

  ; -- ELSIF #1
  ; [sparrow-http-bodies.adb:25:7]
L8:
  %t95 = load {ptr, ptr}, ptr @sparrow__http__delivery__pipes
  %t96 = inttoptr i64 0 to ptr
  %t98 = extractvalue {ptr, ptr} %t95, 0
  %t97 = icmp ne ptr %t98, %t96
  %t99 = zext i1 %t97 to i8
  %t100 = icmp ne i8 %t99, 0
  br label %Landthen_check27
Landthen_check27:
  br i1 %t100, label %Landthen_right25, label %Landthen_done26
Landthen_right25:
  %t102 = getelementptr i8, ptr %id_s12640, i64 0  ; field
  %t103 = load i32, ptr %t102  ; .Reactor
  %t104 = load {ptr, ptr}, ptr @sparrow__http__delivery__pipes
  %a.data.105 = extractvalue {ptr, ptr} %t104, 0
  %t106 = icmp eq ptr %a.data.105, null
  br i1 %t106, label %L28, label %L29, !prof !0
L28:
  br label %L14  ; access-to-object attribute prefix is null
L29:
  %a.bounds.107 = extractvalue {ptr, ptr} %t104, 1
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.107, i32 0
  %a1.first.109 = load i32, ptr %a1.first.addr.108
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.107, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %t112 = icmp sge i32 %t103, %a1.first.109
  %t113 = icmp sle i32 %t103, %a1.last.111
  %t114 = and i1 %t112, %t113
  %t115 = zext i1 %t114 to i8
  %t116 = icmp ne i8 %t115, 0
  br label %Landthen_merge30
Landthen_merge30:
  br label %Landthen_done26
Landthen_done26:
  %t117 = phi i1 [ false, %Landthen_check27 ], [ %t116, %Landthen_merge30 ]
  %t118 = zext i1 %t117 to i8
  %t119 = icmp ne i8 %t118, 0
  br label %Landthen_check33
Landthen_check33:
  br i1 %t119, label %Landthen_right31, label %Landthen_done32
Landthen_right31:
  ; apply Pipes (symbol)
  %t120 = load {ptr, ptr}, ptr @sparrow__http__delivery__pipes
  %a.data.121 = extractvalue {ptr, ptr} %t120, 0
  %a.bounds.122 = extractvalue {ptr, ptr} %t120, 1
  %a1.first.addr.123 = getelementptr inbounds i32, ptr %a.bounds.122, i32 0
  %a1.first.124 = load i32, ptr %a1.first.addr.123
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds.122, i32 1
  %a1.last.126 = load i32, ptr %a1.last.addr.125
  %t127 = icmp eq ptr %a.data.121, null
  br i1 %t127, label %L34, label %L35, !prof !0
L34:
  br label %L14  ; access check (null dereference)
L35:
  %t129 = getelementptr i8, ptr %id_s12640, i64 0  ; field
  %t130 = load i32, ptr %t129  ; .Reactor
  %a.last.131 = sext i32 %t130 to i64
  %t132 = sext i32 %a1.first.124 to i64
  %t133 = sext i32 %a1.last.126 to i64
  %index.offset.134 = sub i64 %a.last.131, %t132  ; index - first
  %t135 = sub i64 %t133, %t132
  %t136 = add i64 %t135, 1
  %t137 = icmp slt i64 %t136, 1
  %index.room.138 = select i1 %t137, i64 0, i64 %t136  ; the elements
  %index.outside.139 = icmp uge i64 %index.offset.134, %index.room.138
  br i1 %index.outside.139, label %L36, label %L37, !prof !0
L36:
  br label %L14  ; index check failed
L37:
  %t140 = sext i32 %t130 to i64
  %t141 = sext i32 %a1.first.124 to i64
  %elt.offset.142 = sub nsw i64 %t140, %t141  ; index - A'FIRST
  %a.elt.addr.143 = getelementptr inbounds {ptr, ptr}, ptr %a.data.121, i64 %elt.offset.142  ; &A (I)
  %a.elt.144 = load {ptr, ptr}, ptr %a.elt.addr.143  ; A (I)
  %t145 = inttoptr i64 0 to ptr
  %t147 = extractvalue {ptr, ptr} %a.elt.144, 0
  %t146 = icmp ne ptr %t147, %t145
  %t148 = zext i1 %t146 to i8
  %t149 = icmp ne i8 %t148, 0
  br label %Landthen_merge38
Landthen_merge38:
  br label %Landthen_done32
Landthen_done32:
  %t150 = phi i1 [ false, %Landthen_check33 ], [ %t149, %Landthen_merge38 ]
  %t151 = zext i1 %t150 to i8
  %t152 = icmp ne i8 %t151, 0
  br label %Landthen_check41
Landthen_check41:
  br i1 %t152, label %Landthen_right39, label %Landthen_done40
Landthen_right39:
  %t154 = getelementptr i8, ptr %id_s12640, i64 4  ; field
  %t155 = load i32, ptr %t154  ; .Slot
  ; apply Pipes (symbol)
  %t156 = load {ptr, ptr}, ptr @sparrow__http__delivery__pipes
  %a.data.157 = extractvalue {ptr, ptr} %t156, 0
  %a.bounds.158 = extractvalue {ptr, ptr} %t156, 1
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds.158, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.158, i32 1
  %a1.last.162 = load i32, ptr %a1.last.addr.161
  %t163 = icmp eq ptr %a.data.157, null
  br i1 %t163, label %L42, label %L43, !prof !0
L42:
  br label %L14  ; access check (null dereference)
L43:
  %t165 = getelementptr i8, ptr %id_s12640, i64 0  ; field
  %t166 = load i32, ptr %t165  ; .Reactor
  %a.last.167 = sext i32 %t166 to i64
  %t168 = sext i32 %a1.first.160 to i64
  %t169 = sext i32 %a1.last.162 to i64
  %index.offset.170 = sub i64 %a.last.167, %t168  ; index - first
  %t171 = sub i64 %t169, %t168
  %t172 = add i64 %t171, 1
  %t173 = icmp slt i64 %t172, 1
  %index.room.174 = select i1 %t173, i64 0, i64 %t172  ; the elements
  %index.outside.175 = icmp uge i64 %index.offset.170, %index.room.174
  br i1 %index.outside.175, label %L44, label %L45, !prof !0
L44:
  br label %L14  ; index check failed
L45:
  %t176 = sext i32 %t166 to i64
  %t177 = sext i32 %a1.first.160 to i64
  %elt.offset.178 = sub nsw i64 %t176, %t177  ; index - A'FIRST
  %a.elt.addr.179 = getelementptr inbounds {ptr, ptr}, ptr %a.data.157, i64 %elt.offset.178  ; &A (I)
  %a.elt.180 = load {ptr, ptr}, ptr %a.elt.addr.179  ; A (I)
  %a.data.181 = extractvalue {ptr, ptr} %a.elt.180, 0
  %t182 = icmp eq ptr %a.data.181, null
  br i1 %t182, label %L46, label %L47, !prof !0
L46:
  br label %L14  ; access-to-object attribute prefix is null
L47:
  %a.bounds.183 = extractvalue {ptr, ptr} %a.elt.180, 1
  %a1.first.addr.184 = getelementptr inbounds i32, ptr %a.bounds.183, i32 0
  %a1.first.185 = load i32, ptr %a1.first.addr.184
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.183, i32 1
  %a1.last.187 = load i32, ptr %a1.last.addr.186
  %t188 = icmp sge i32 %t155, %a1.first.185
  %t189 = icmp sle i32 %t155, %a1.last.187
  %t190 = and i1 %t188, %t189
  %t191 = zext i1 %t190 to i8
  %t192 = icmp ne i8 %t191, 0
  br label %Landthen_merge48
Landthen_merge48:
  br label %Landthen_done40
Landthen_done40:
  %t193 = phi i1 [ false, %Landthen_check41 ], [ %t192, %Landthen_merge48 ]
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L49, label %L50  ; ELSIF cond
L49:
  ; [sparrow-http-bodies.adb:28:10]
  ; ASSIGN Pipe :=
  ; apply Pipes (symbol)
  %t196 = load {ptr, ptr}, ptr @sparrow__http__delivery__pipes
  %a.data.197 = extractvalue {ptr, ptr} %t196, 0
  %a.bounds.198 = extractvalue {ptr, ptr} %t196, 1
  %a1.first.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 0
  %a1.first.200 = load i32, ptr %a1.first.addr.199
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  %a1.last.202 = load i32, ptr %a1.last.addr.201
  %t203 = icmp eq ptr %a.data.197, null
  br i1 %t203, label %L51, label %L52, !prof !0
L51:
  br label %L14  ; access check (null dereference)
L52:
  %t205 = getelementptr i8, ptr %id_s12640, i64 0  ; field
  %t206 = load i32, ptr %t205  ; .Reactor
  %a.last.207 = sext i32 %t206 to i64
  %t208 = sext i32 %a1.first.200 to i64
  %t209 = sext i32 %a1.last.202 to i64
  %index.offset.210 = sub i64 %a.last.207, %t208  ; index - first
  %t211 = sub i64 %t209, %t208
  %t212 = add i64 %t211, 1
  %t213 = icmp slt i64 %t212, 1
  %index.room.214 = select i1 %t213, i64 0, i64 %t212  ; the elements
  %index.outside.215 = icmp uge i64 %index.offset.210, %index.room.214
  br i1 %index.outside.215, label %L53, label %L54, !prof !0
L53:
  br label %L14  ; index check failed
L54:
  %t216 = sext i32 %t206 to i64
  %t217 = sext i32 %a1.first.200 to i64
  %elt.offset.218 = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr.219 = getelementptr inbounds {ptr, ptr}, ptr %a.data.197, i64 %elt.offset.218  ; &A (I)
  %a.elt.220 = load {ptr, ptr}, ptr %a.elt.addr.219  ; A (I)
  %a.data.221 = extractvalue {ptr, ptr} %a.elt.220, 0
  %a.bounds.222 = extractvalue {ptr, ptr} %a.elt.220, 1
  %a1.first.addr.223 = getelementptr inbounds i32, ptr %a.bounds.222, i32 0
  %a1.first.224 = load i32, ptr %a1.first.addr.223
  %a1.last.addr.225 = getelementptr inbounds i32, ptr %a.bounds.222, i32 1
  %a1.last.226 = load i32, ptr %a1.last.addr.225
  %t227 = icmp eq ptr %a.data.221, null
  br i1 %t227, label %L55, label %L56, !prof !0
L55:
  br label %L14  ; access check (null dereference)
L56:
  %t229 = getelementptr i8, ptr %id_s12640, i64 4  ; field
  %t230 = load i32, ptr %t229  ; .Slot
  %a.last.231 = sext i32 %t230 to i64
  %t232 = sext i32 %a1.first.224 to i64
  %t233 = sext i32 %a1.last.226 to i64
  %index.offset.234 = sub i64 %a.last.231, %t232  ; index - first
  %t235 = sub i64 %t233, %t232
  %t236 = add i64 %t235, 1
  %t237 = icmp slt i64 %t236, 1
  %index.room.238 = select i1 %t237, i64 0, i64 %t236  ; the elements
  %index.outside.239 = icmp uge i64 %index.offset.234, %index.room.238
  br i1 %index.outside.239, label %L57, label %L58, !prof !0
L57:
  br label %L14  ; index check failed
L58:
  %t240 = sext i32 %t230 to i64
  %t241 = sext i32 %a1.first.224 to i64
  %elt.offset.242 = sub nsw i64 %t240, %t241  ; index - A'FIRST
  %a.elt.addr.243 = getelementptr inbounds ptr, ptr %a.data.221, i64 %elt.offset.242  ; &A (I)
  %a.elt.244 = load ptr, ptr %a.elt.addr.243  ; A (I)
  store ptr %a.elt.244, ptr %pipe_s12641  ; assignment
  br label %L6
L50:
  br label %L6
  ; -- END IF
L6:
  ; [sparrow-http-bodies.adb:30:7]
  ; IF statement
  ; -- evaluate condition
  %t246 = load ptr, ptr %pipe_s12641
  %t247 = inttoptr i64 0 to ptr
  %t248 = icmp eq ptr %t246, %t247
  %t249 = zext i1 %t248 to i8
  %t250 = icmp ne i8 %t249, 0
  br i1 %t250, label %L60, label %L61  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L60:
  ; [sparrow-http-bodies.adb:31:10]
  ; RAISE sparrow__http__bodies__body_error
  %t251 = getelementptr [41 x i8], ptr @.str2, i64 0, i64 0
  store ptr %t251, ptr @__pending_detail  ; the next raise's message
  %t252 = ptrtoint ptr @__exc.sparrow__http__bodies__body_error to i64
  call void @__ada_raise(i64 %t252)  ; raise statement
  unreachable
L61:
  br label %L59
  ; -- END IF
L59:
  ; [sparrow-http-bodies.adb:34:7]
  ; CALL Take
  ; apply Take (symbol)
  ; Entry call: Take
  %t253 = load ptr, ptr %pipe_s12641
  %t254 = icmp eq ptr %t253, null
  br i1 %t254, label %L62, label %L63, !prof !0
L62:
  br label %L14  ; access check (null dereference)
L63:
  %t255 = call ptr @llvm.stacksave.p0()
  %t258 = getelementptr i8, ptr %id_s12640, i64 8  ; field
  %t259 = load i32, ptr %t258  ; .Generation
  %t260 = sext i32 %t259 to i64
  %t261 = getelementptr i64, ptr %t256, i64 0
  store i64 %t260, ptr %t261
  %t263 = getelementptr i8, ptr %id_s12640, i64 12  ; field
  %t264 = load i32, ptr %t263  ; .Stream
  %t265 = sext i32 %t264 to i64
  %t266 = getelementptr i64, ptr %t256, i64 1
  store i64 %t265, ptr %t266
  %t267 = load {ptr, ptr}, ptr %into_s12638
  store {ptr, ptr} %t267, ptr %t268
  %t269 = ptrtoint ptr %t268 to i64
  %t270 = getelementptr i64, ptr %t256, i64 2
  store i64 %t269, ptr %t270
  %t272 = load i32, ptr %last_s12639
  %t273 = sext i32 %t272 to i64
  %t274 = getelementptr i64, ptr %t256, i64 3
  store i64 %t273, ptr %t274
  %t276 = load i8, ptr %state_s12642
  %t277 = sext i8 %t276 to i64
  %t278 = getelementptr i64, ptr %t256, i64 4
  store i64 %t277, ptr %t278
  %t280 = load i16, ptr %status_s12643
  %t281 = sext i16 %t280 to i64
  %t282 = getelementptr i64, ptr %t256, i64 5
  store i64 %t281, ptr %t282
  %t284 = load i8, ptr %wanted_more_s12644
  %t285 = sext i8 %t284 to i64
  %t286 = getelementptr i64, ptr %t256, i64 6
  store i64 %t285, ptr %t286
  %t287 = add i32 0, 0  ; static level
  %t288 = getelementptr i8, ptr %t253, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t287, ptr %t288 monotonic, align 4  ; the level its bodies read
  %t289 = add i32 0, 0  ; entry index (simple entry)
  %t290 = sext i32 %t289 to i64
  %t291 = add i64 0, 9223372036854775807  ; no deadline
  %t292 = call i8 @__ada_prot_entry_call(ptr %t253, i64 %t290, ptr %t256, i64 %t291)
  %t293 = load ptr, ptr @__self_task
  %t294 = icmp ne ptr %t293, null
  br i1 %t294, label %L65, label %L64
L65:
  %t295 = getelementptr i8, ptr %t293, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t296 = load atomic i8, ptr %t295 monotonic, align 1
  %t297 = icmp ne i8 %t296, 0
  br i1 %t297, label %L66, label %L64, !prof !0
L66:
  br label %L67
L67:
  %t298 = ptrtoint ptr @__exc.abort to i64
  call void @__ada_raise(i64 %t298)  ; an aborted task completes here, unwinding to its body
  unreachable
L64:
  %t299 = getelementptr i64, ptr %t256, i64 3
  %t300 = load i64, ptr %t299
  %t301 = trunc i64 %t300 to i32
  %t304 = icmp sge i32 %t301, 0
  %t305 = icmp sle i32 %t301, 2147483647
  %t306 = and i1 %t304, %t305
  br i1 %t306, label %L69, label %L68, !prof !1
L68:
  br label %L14  ; bound check
L69:
  store i32 %t301, ptr %last_s12639  ; OUT param copy-back
  %t307 = getelementptr i64, ptr %t256, i64 4
  %t308 = load i64, ptr %t307
  %t309 = trunc i64 %t308 to i8
  %t312 = sext i8 %t309 to i32
  %t313 = icmp sge i32 %t312, 0
  %t314 = icmp sle i32 %t312, 2
  %t315 = and i1 %t313, %t314
  br i1 %t315, label %L71, label %L70, !prof !1
L70:
  br label %L14  ; bound check
L71:
  store i8 %t309, ptr %state_s12642  ; OUT param copy-back
  %t316 = getelementptr i64, ptr %t256, i64 5
  %t317 = load i64, ptr %t316
  %t318 = trunc i64 %t317 to i16
  %t321 = sext i16 %t318 to i32
  %t322 = icmp sge i32 %t321, 100
  %t323 = icmp sle i32 %t321, 599
  %t324 = and i1 %t322, %t323
  br i1 %t324, label %L73, label %L72, !prof !1
L72:
  br label %L14  ; bound check
L73:
  store i16 %t318, ptr %status_s12643  ; OUT param copy-back
  %t325 = getelementptr i64, ptr %t256, i64 6
  %t326 = load i64, ptr %t325
  %t327 = trunc i64 %t326 to i8
  %t330 = sext i8 %t327 to i32
  %t331 = icmp sge i32 %t330, 0
  %t332 = icmp sle i32 %t330, 1
  %t333 = and i1 %t331, %t332
  br i1 %t333, label %L75, label %L74, !prof !1
L74:
  br label %L14  ; bound check
L75:
  store i8 %t327, ptr %wanted_more_s12644  ; OUT param copy-back
  call void @llvm.stackrestore.p0(ptr %t255)
  ; [sparrow-http-bodies.adb:35:7]
  ; IF statement
  ; -- evaluate condition
  %t334 = load i8, ptr %wanted_more_s12644
  %t335 = icmp ne i8 %t334, 0
  br i1 %t335, label %L77, label %L78  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L77:
  ; [sparrow-http-bodies.adb:36:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-bodies.adb:37:13]
  ; VAR Item : ptr
  %t337 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__delivery__job_access, i64 1894)  ; collection pool
  call void @llvm.memset.p0.i64(ptr %t337, i8 0, i64 1894, i1 false)  ; access subcomponents = null
  %t339 = getelementptr i8, ptr %t337, i64 0  ; Kind default
  store i8 0, ptr %t339
  %t341 = getelementptr i8, ptr %t337, i64 1732  ; Binary default
  store i8 0, ptr %t341
  %t342 = add i32 0, 0
  %t345 = icmp sge i32 %t342, 0
  %t346 = icmp sle i32 %t342, 2147483647
  %t347 = and i1 %t345, %t346
  br i1 %t347, label %L80, label %L79, !prof !1
L79:
  br label %L14  ; bound check
L80:
  %t348 = getelementptr i8, ptr %t337, i64 1733  ; Endpoint default
  store i32 %t342, ptr %t348
  %t349 = add i32 0, 1
  %t352 = icmp sge i32 %t349, 1
  %t353 = icmp sle i32 %t349, 2147483647
  %t354 = and i1 %t352, %t353
  br i1 %t354, label %L82, label %L81, !prof !1
L81:
  br label %L14  ; bound check
L82:
  %t355 = getelementptr i8, ptr %t337, i64 1737  ; Reactor default
  store i32 %t349, ptr %t355
  %t356 = add i32 0, 1
  %t359 = icmp sge i32 %t356, 1
  %t360 = icmp sle i32 %t356, 2147483647
  %t361 = and i1 %t359, %t360
  br i1 %t361, label %L84, label %L83, !prof !1
L83:
  br label %L14  ; bound check
L84:
  %t362 = getelementptr i8, ptr %t337, i64 1741  ; Slot default
  store i32 %t356, ptr %t362
  %t363 = add i32 0, 0
  %t366 = icmp sge i32 %t363, 0
  %t367 = icmp sle i32 %t363, 2147483647
  %t368 = and i1 %t366, %t367
  br i1 %t368, label %L86, label %L85, !prof !1
L85:
  br label %L14  ; bound check
L86:
  %t369 = getelementptr i8, ptr %t337, i64 1745  ; Generation default
  store i32 %t363, ptr %t369
  %t370 = add i32 0, 0
  %t373 = icmp sge i32 %t370, 0
  %t374 = icmp sle i32 %t370, 2147483647
  %t375 = and i1 %t373, %t374
  br i1 %t375, label %L88, label %L87, !prof !1
L87:
  br label %L14  ; bound check
L88:
  %t376 = getelementptr i8, ptr %t337, i64 1749  ; Stream default
  store i32 %t370, ptr %t376
  %t378 = getelementptr i8, ptr %t337, i64 1753  ; Trace default
  call void @llvm.memcpy.p0.p0.i64(ptr %t378, ptr @sparrow__http__no_trace, i64 133, i1 false)  ; Trace default memcpy
  %t379 = getelementptr i8, ptr %t337, i64 1  ; Request
  %t380 = add i32 0, 0
  %t383 = icmp sge i32 %t380, 0
  %t384 = icmp sle i32 %t380, 8
  %t385 = and i1 %t383, %t384
  br i1 %t385, label %L90, label %L89, !prof !1
L89:
  br label %L14  ; bound check
L90:
  %t386 = getelementptr i8, ptr %t379, i64 1438  ; Parameter_Total default
  store i32 %t380, ptr %t386
  %t388 = getelementptr i8, ptr %t379, i64 1601  ; Streamed default
  store i8 0, ptr %t388
  call void @llvm.memset.p0.i64(ptr %t389, i8 32, i64 45, i1 false)  ; aggregate components 0 .. 44
  %t392 = icmp ne i32 1, 1
  br i1 %t392, label %L91, label %L92, !prof !0
L91:
  br label %L14  ; record component array default does not slide
L92:
  %t393 = getelementptr i8, ptr %t379, i64 1602  ; Client default
  call void @llvm.memcpy.p0.p0.i64(ptr %t393, ptr %t389, i64 45, i1 false)  ; Client default memcpy
  %t394 = add i32 0, 0
  %t397 = icmp sge i32 %t394, 0
  %t398 = icmp sle i32 %t394, 45
  %t399 = and i1 %t397, %t398
  br i1 %t399, label %L94, label %L93, !prof !1
L93:
  br label %L14  ; bound check
L94:
  %t400 = getelementptr i8, ptr %t379, i64 1647  ; Client_Length default
  store i32 %t394, ptr %t400
  %t401 = getelementptr i8, ptr %t379, i64 0  ; Bytes
  %t402 = add i32 0, 0
  %t405 = icmp sge i32 %t402, 0
  %t406 = icmp sle i32 %t402, 2147483647
  %t407 = and i1 %t405, %t406
  br i1 %t407, label %L96, label %L95, !prof !1
L95:
  br label %L14  ; bound check
L96:
  %t408 = getelementptr i8, ptr %t401, i64 16  ; Length default
  store i32 %t402, ptr %t408
  %t410 = getelementptr i8, ptr %t401, i64 20  ; Overflowed default
  store i8 0, ptr %t410
  %t411 = getelementptr i8, ptr %t401, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t411  ; access default = null
  %t412 = getelementptr i8, ptr %t379, i64 21  ; Head
  %t414 = getelementptr i8, ptr %t412, i64 0  ; Outcome
  store i8 1, ptr %t414
  %t417 = sext i8 1 to i32
  %t418 = icmp sge i32 %t417, 0
  %t419 = icmp sle i32 %t417, 2
  %t420 = and i1 %t418, %t419
  br i1 %t420, label %L98, label %L97, !prof !1
L97:
  br label %L14  ; bound check
L98:
  %t421 = getelementptr i8, ptr %t412, i64 0  ; field
  %t422 = load i8, ptr %t421  ; .Outcome
  %t423 = getelementptr i8, ptr %t412, i64 0  ; Outcome disc bind
  %t425 = icmp eq i8 %t422, 0
  br i1 %t425, label %L99, label %L100
L99:
  br label %L100
L100:
  %t427 = icmp eq i8 %t422, 0
  br i1 %t427, label %L101, label %L102
L101:
  %t428 = getelementptr i8, ptr %t412, i64 2  ; Verb_Text
  %t429 = add i32 0, 1
  %t432 = icmp sge i32 %t429, 1
  %t433 = icmp sle i32 %t429, 2147483647
  %t434 = and i1 %t432, %t433
  br i1 %t434, label %L104, label %L103, !prof !1
L103:
  br label %L14  ; bound check
L104:
  %t435 = getelementptr i8, ptr %t428, i64 0  ; First default
  store i32 %t429, ptr %t435
  %t436 = add i32 0, 0
  %t439 = icmp sge i32 %t436, 0
  %t440 = icmp sle i32 %t436, 2147483647
  %t441 = and i1 %t439, %t440
  br i1 %t441, label %L106, label %L105, !prof !1
L105:
  br label %L14  ; bound check
L106:
  %t442 = getelementptr i8, ptr %t428, i64 4  ; Last default
  store i32 %t436, ptr %t442
  br label %L102
L102:
  %t444 = icmp eq i8 %t422, 0
  br i1 %t444, label %L107, label %L108
L107:
  %t445 = getelementptr i8, ptr %t412, i64 10  ; Path
  %t446 = add i32 0, 1
  %t449 = icmp sge i32 %t446, 1
  %t450 = icmp sle i32 %t446, 2147483647
  %t451 = and i1 %t449, %t450
  br i1 %t451, label %L110, label %L109, !prof !1
L109:
  br label %L14  ; bound check
L110:
  %t452 = getelementptr i8, ptr %t445, i64 0  ; First default
  store i32 %t446, ptr %t452
  %t453 = add i32 0, 0
  %t456 = icmp sge i32 %t453, 0
  %t457 = icmp sle i32 %t453, 2147483647
  %t458 = and i1 %t456, %t457
  br i1 %t458, label %L112, label %L111, !prof !1
L111:
  br label %L14  ; bound check
L112:
  %t459 = getelementptr i8, ptr %t445, i64 4  ; Last default
  store i32 %t453, ptr %t459
  br label %L108
L108:
  %t461 = icmp eq i8 %t422, 0
  br i1 %t461, label %L113, label %L114
L113:
  %t462 = getelementptr i8, ptr %t412, i64 18  ; Query
  %t463 = add i32 0, 1
  %t466 = icmp sge i32 %t463, 1
  %t467 = icmp sle i32 %t463, 2147483647
  %t468 = and i1 %t466, %t467
  br i1 %t468, label %L116, label %L115, !prof !1
L115:
  br label %L14  ; bound check
L116:
  %t469 = getelementptr i8, ptr %t462, i64 0  ; First default
  store i32 %t463, ptr %t469
  %t470 = add i32 0, 0
  %t473 = icmp sge i32 %t470, 0
  %t474 = icmp sle i32 %t470, 2147483647
  %t475 = and i1 %t473, %t474
  br i1 %t475, label %L118, label %L117, !prof !1
L117:
  br label %L14  ; bound check
L118:
  %t476 = getelementptr i8, ptr %t462, i64 4  ; Last default
  store i32 %t470, ptr %t476
  br label %L114
L114:
  %t478 = icmp eq i8 %t422, 0
  br i1 %t478, label %L119, label %L120
L119:
  %t481 = getelementptr i8, ptr %t412, i64 26  ; Headers
  %t485 = icmp uge i64 0, 64
  br i1 %t485, label %L124, label %L121, !prof !5  ; -> loop.exit / loop.init
L121:
  store i64 0, ptr %t483
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L122
L122:
  %t487 = load i64, ptr %t483
  %t488 = mul i64 %t487, 16
  %t489 = getelementptr i8, ptr %t481, i64 %t488
  %t490 = getelementptr i8, ptr %t489, i64 0  ; Name
  %t491 = add i32 0, 1
  %t494 = icmp sge i32 %t491, 1
  %t495 = icmp sle i32 %t491, 2147483647
  %t496 = and i1 %t494, %t495
  br i1 %t496, label %L126, label %L125, !prof !1
L125:
  br label %L14  ; bound check
L126:
  %t497 = getelementptr i8, ptr %t490, i64 0  ; First default
  store i32 %t491, ptr %t497
  %t498 = add i32 0, 0
  %t501 = icmp sge i32 %t498, 0
  %t502 = icmp sle i32 %t498, 2147483647
  %t503 = and i1 %t501, %t502
  br i1 %t503, label %L128, label %L127, !prof !1
L127:
  br label %L14  ; bound check
L128:
  %t504 = getelementptr i8, ptr %t490, i64 4  ; Last default
  store i32 %t498, ptr %t504
  %t505 = getelementptr i8, ptr %t489, i64 8  ; Value
  %t506 = add i32 0, 1
  %t509 = icmp sge i32 %t506, 1
  %t510 = icmp sle i32 %t506, 2147483647
  %t511 = and i1 %t509, %t510
  br i1 %t511, label %L130, label %L129, !prof !1
L129:
  br label %L14  ; bound check
L130:
  %t512 = getelementptr i8, ptr %t505, i64 0  ; First default
  store i32 %t506, ptr %t512
  %t513 = add i32 0, 0
  %t516 = icmp sge i32 %t513, 0
  %t517 = icmp sle i32 %t513, 2147483647
  %t518 = and i1 %t516, %t517
  br i1 %t518, label %L132, label %L131, !prof !1
L131:
  br label %L14  ; bound check
L132:
  %t519 = getelementptr i8, ptr %t505, i64 4  ; Last default
  store i32 %t513, ptr %t519
  br label %L123
L123:
  %t520 = add nuw i64 %t487, 1
  store i64 %t520, ptr %t483
  %t521 = icmp ult i64 %t520, 64
  br i1 %t521, label %L122, label %L124
L124:
  br label %L120
L120:
  %t523 = icmp eq i8 %t422, 0
  br i1 %t523, label %L133, label %L134
L133:
  br label %L134
L134:
  %t525 = icmp eq i8 %t422, 0
  br i1 %t525, label %L135, label %L136
L135:
  br label %L136
L136:
  %t527 = icmp eq i8 %t422, 0
  br i1 %t527, label %L137, label %L138
L137:
  br label %L138
L138:
  %t529 = icmp eq i8 %t422, 0
  br i1 %t529, label %L139, label %L140
L139:
  br label %L140
L140:
  %t531 = icmp eq i8 %t422, 0
  br i1 %t531, label %L141, label %L142
L141:
  br label %L142
L142:
  %t533 = icmp eq i8 %t422, 2
  br i1 %t533, label %L143, label %L144
L143:
  br label %L144
L144:
  %t535 = icmp eq i8 %t422, 0
  br i1 %t535, label %L145, label %L146
L145:
  %t538 = icmp sgt i8 1, 64
  br i1 %t538, label %L147, label %L148
L148:
  %t541 = sext i8 1 to i32
  %t542 = icmp sge i32 %t541, 1
  %t543 = icmp sle i32 %t541, 64
  %t544 = and i1 %t542, %t543
  br i1 %t544, label %L150, label %L149, !prof !1
L149:
  br label %L14  ; bound check
L150:
  %t547 = sext i8 64 to i32
  %t548 = icmp sge i32 %t547, 1
  %t549 = icmp sle i32 %t547, 64
  %t550 = and i1 %t548, %t549
  br i1 %t550, label %L152, label %L151, !prof !1
L151:
  br label %L14  ; bound check
L152:
  br label %L147
L147:
  br label %L146
L146:
  %t553 = getelementptr i8, ptr %t379, i64 1086  ; Parameters
  %t557 = icmp uge i64 0, 8
  br i1 %t557, label %L156, label %L153, !prof !5  ; -> loop.exit / loop.init
L153:
  store i64 0, ptr %t555
  %iteration.mark.558 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L154
L154:
  %t559 = load i64, ptr %t555
  %t560 = mul i64 %t559, 44
  %t561 = getelementptr i8, ptr %t553, i64 %t560
  call void @llvm.memset.p0.i64(ptr %t562, i8 32, i64 32, i1 false)  ; aggregate components 0 .. 31
  %t565 = icmp ne i32 1, 1
  br i1 %t565, label %L157, label %L158, !prof !0
L157:
  br label %L14  ; record component array default does not slide
L158:
  %t566 = getelementptr i8, ptr %t561, i64 0  ; Name default
  call void @llvm.memcpy.p0.p0.i64(ptr %t566, ptr %t562, i64 32, i1 false)  ; Name default memcpy
  %t567 = add i32 0, 0
  %t570 = icmp sge i32 %t567, 0
  %t571 = icmp sle i32 %t567, 32
  %t572 = and i1 %t570, %t571
  br i1 %t572, label %L160, label %L159, !prof !1
L159:
  br label %L14  ; bound check
L160:
  %t573 = getelementptr i8, ptr %t561, i64 32  ; Name_Length default
  store i32 %t567, ptr %t573
  %t576 = getelementptr i8, ptr %t561, i64 36  ; Value
  %t577 = add i32 0, 1
  %t580 = icmp sge i32 %t577, 1
  %t581 = icmp sle i32 %t577, 2147483647
  %t582 = and i1 %t580, %t581
  br i1 %t582, label %L162, label %L161, !prof !1
L161:
  br label %L14  ; bound check
L162:
  %t583 = getelementptr i8, ptr %t576, i64 0  ; First default
  store i32 %t577, ptr %t583
  %t584 = add i32 0, 0
  %t587 = icmp sge i32 %t584, 0
  %t588 = icmp sle i32 %t584, 2147483647
  %t589 = and i1 %t587, %t588
  br i1 %t589, label %L164, label %L163, !prof !1
L163:
  br label %L14  ; bound check
L164:
  %t590 = getelementptr i8, ptr %t576, i64 4  ; Last default
  store i32 %t584, ptr %t590
  br label %L155
L155:
  %t591 = add nuw i64 %t559, 1
  store i64 %t591, ptr %t555
  %t592 = icmp ult i64 %t591, 8
  br i1 %t592, label %L154, label %L156
L156:
  %t593 = getelementptr i8, ptr %t379, i64 1442  ; Called
  %t595 = getelementptr i8, ptr %t593, i64 0  ; Worker default
  store i16 0, ptr %t595
  %t596 = add i32 0, 0
  %t597 = getelementptr i8, ptr %t593, i64 2  ; Now default
  %t598 = sext i32 %t596 to i64
  store i64 %t598, ptr %t597
  %t600 = getelementptr i8, ptr %t593, i64 10  ; Connection default
  call void @llvm.memcpy.p0.p0.i64(ptr %t600, ptr @sparrow__http__no_connection, i64 16, i1 false)  ; Connection default memcpy
  %t602 = getelementptr i8, ptr %t593, i64 26  ; Trace default
  call void @llvm.memcpy.p0.p0.i64(ptr %t602, ptr @sparrow__http__no_trace, i64 133, i1 false)  ; Trace default memcpy
  %t605 = getelementptr i8, ptr %t337, i64 1652  ; Response
  %t607 = getelementptr i8, ptr %t605, i64 0  ; Status default
  store i16 200, ptr %t607
  %t609 = getelementptr i8, ptr %t605, i64 44  ; Close default
  store i8 0, ptr %t609
  %t611 = getelementptr i8, ptr %t605, i64 45  ; Mode default
  store i8 0, ptr %t611
  %t613 = getelementptr i8, ptr %t605, i64 46  ; Heartbeat default
  store i8 0, ptr %t613
  %t614 = add i32 0, 0
  %t617 = icmp sge i32 %t614, 0
  %t618 = icmp sle i32 %t614, 2147483647
  %t619 = and i1 %t617, %t618
  br i1 %t619, label %L166, label %L165, !prof !1
L165:
  br label %L14  ; bound check
L166:
  %t620 = getelementptr i8, ptr %t605, i64 47  ; Endpoint default
  store i32 %t614, ptr %t620
  %t621 = getelementptr i8, ptr %t605, i64 2  ; Headers
  %t622 = add i32 0, 0
  %t625 = icmp sge i32 %t622, 0
  %t626 = icmp sle i32 %t622, 2147483647
  %t627 = and i1 %t625, %t626
  br i1 %t627, label %L168, label %L167, !prof !1
L167:
  br label %L14  ; bound check
L168:
  %t628 = getelementptr i8, ptr %t621, i64 16  ; Length default
  store i32 %t622, ptr %t628
  %t630 = getelementptr i8, ptr %t621, i64 20  ; Overflowed default
  store i8 0, ptr %t630
  %t631 = getelementptr i8, ptr %t621, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t631  ; access default = null
  %t632 = getelementptr i8, ptr %t605, i64 23  ; Content
  %t633 = add i32 0, 0
  %t636 = icmp sge i32 %t633, 0
  %t637 = icmp sle i32 %t633, 2147483647
  %t638 = and i1 %t636, %t637
  br i1 %t638, label %L170, label %L169, !prof !1
L169:
  br label %L14  ; bound check
L170:
  %t639 = getelementptr i8, ptr %t632, i64 16  ; Length default
  store i32 %t633, ptr %t639
  %t641 = getelementptr i8, ptr %t632, i64 20  ; Overflowed default
  store i8 0, ptr %t641
  %t642 = getelementptr i8, ptr %t632, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t642  ; access default = null
  %t643 = getelementptr i8, ptr %t337, i64 1703  ; Action
  store ptr null, ptr %t643  ; access default = null
  %t644 = getelementptr i8, ptr %t337, i64 1711  ; Data
  %t645 = add i32 0, 0
  %t648 = icmp sge i32 %t645, 0
  %t649 = icmp sle i32 %t645, 2147483647
  %t650 = and i1 %t648, %t649
  br i1 %t650, label %L172, label %L171, !prof !1
L171:
  br label %L14  ; bound check
L172:
  %t651 = getelementptr i8, ptr %t644, i64 16  ; Length default
  store i32 %t645, ptr %t651
  %t653 = getelementptr i8, ptr %t644, i64 20  ; Overflowed default
  store i8 0, ptr %t653
  %t654 = getelementptr i8, ptr %t644, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t654  ; access default = null
  %t655 = getelementptr i8, ptr %t337, i64 1886  ; Next
  store ptr null, ptr %t655  ; access default = null
  store ptr %t337, ptr %item_s12646
  ; [sparrow-http-bodies.adb:39:13]
  ; ASSIGN .Kind :=
  %t656 = load ptr, ptr %item_s12646
  %t657 = icmp eq ptr %t656, null
  br i1 %t657, label %L173, label %L174, !prof !0
L173:
  br label %L14  ; access check (null dereference)
L174:
  %t658 = getelementptr i8, ptr %t656, i64 0  ; field
  ; bound check omitted: the operands confine the value to Job_Kind
  store i8 5, ptr %t658  ; assignment
  ; [sparrow-http-bodies.adb:40:13]
  ; ASSIGN .Reactor :=
  %t660 = load ptr, ptr %item_s12646
  %t661 = icmp eq ptr %t660, null
  br i1 %t661, label %L175, label %L176, !prof !0
L175:
  br label %L14  ; access check (null dereference)
L176:
  %t662 = getelementptr i8, ptr %t660, i64 1737  ; field
  %t664 = getelementptr i8, ptr %id_s12640, i64 0  ; field
  %t665 = load i32, ptr %t664  ; .Reactor
  %t668 = icmp sge i32 %t665, 1
  %t669 = icmp sle i32 %t665, 2147483647
  %t670 = and i1 %t668, %t669
  br i1 %t670, label %L178, label %L177, !prof !1
L177:
  br label %L14  ; bound check
L178:
  store i32 %t665, ptr %t662  ; assignment
  ; [sparrow-http-bodies.adb:41:13]
  ; ASSIGN .Slot :=
  %t671 = load ptr, ptr %item_s12646
  %t672 = icmp eq ptr %t671, null
  br i1 %t672, label %L179, label %L180, !prof !0
L179:
  br label %L14  ; access check (null dereference)
L180:
  %t673 = getelementptr i8, ptr %t671, i64 1741  ; field
  %t675 = getelementptr i8, ptr %id_s12640, i64 4  ; field
  %t676 = load i32, ptr %t675  ; .Slot
  %t679 = icmp sge i32 %t676, 1
  %t680 = icmp sle i32 %t676, 2147483647
  %t681 = and i1 %t679, %t680
  br i1 %t681, label %L182, label %L181, !prof !1
L181:
  br label %L14  ; bound check
L182:
  store i32 %t676, ptr %t673  ; assignment
  ; [sparrow-http-bodies.adb:42:13]
  ; ASSIGN .Generation :=
  %t682 = load ptr, ptr %item_s12646
  %t683 = icmp eq ptr %t682, null
  br i1 %t683, label %L183, label %L184, !prof !0
L183:
  br label %L14  ; access check (null dereference)
L184:
  %t684 = getelementptr i8, ptr %t682, i64 1745  ; field
  %t686 = getelementptr i8, ptr %id_s12640, i64 8  ; field
  %t687 = load i32, ptr %t686  ; .Generation
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t687, ptr %t684  ; assignment
  ; [sparrow-http-bodies.adb:43:13]
  ; ASSIGN .Stream :=
  %t688 = load ptr, ptr %item_s12646
  %t689 = icmp eq ptr %t688, null
  br i1 %t689, label %L185, label %L186, !prof !0
L185:
  br label %L14  ; access check (null dereference)
L186:
  %t690 = getelementptr i8, ptr %t688, i64 1749  ; field
  %t692 = getelementptr i8, ptr %id_s12640, i64 12  ; field
  %t693 = load i32, ptr %t692  ; .Stream
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t693, ptr %t690  ; assignment
  ; [sparrow-http-bodies.adb:44:13]
  ; CALL Post
  ; apply Post (procedure)
  %t696 = load ptr, ptr %item_s12646
  store ptr %t696, ptr %t695  ; copy-in
  call void @sparrow__http__delivery__post_s3915727076(ptr %t695)
  %t697 = load ptr, ptr %t695  ; copy-out
  store ptr %t697, ptr %item_s12646  ; OUT param copy-back
  br label %L76
L78:
  br label %L76
  ; -- END IF
L76:
  ; [sparrow-http-bodies.adb:47:7]
  ; IF statement
  ; -- evaluate condition
  %t698 = load i8, ptr %state_s12642
  %t700 = icmp eq i8 %t698, 2
  %t701 = zext i1 %t700 to i8
  %t702 = icmp ne i8 %t701, 0
  br i1 %t702, label %L188, label %L189  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L188:
  ; [sparrow-http-bodies.adb:48:10]
  ; RAISE sparrow__http__bodies__body_error
  ; apply To_String (function)
  ; [sparrow-http-bodies.adb:49:24]
  ; CASE expression
  ; -- evaluate selecting expression
  %t703 = load i16, ptr %status_s12643
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i16 %t703, label %L193 [ i16 400, label %L191 i16 413, label %L192 ]
  ; -- CASE expression alternatives
L191:
  %t704 = getelementptr [40 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t704, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  br label %L194
L194:
  br label %L190
L192:
  %t707 = getelementptr [50 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.708 = insertvalue {ptr, ptr} undef, ptr %t707, 0
  %fat.709 = insertvalue {ptr, ptr} %fat.data.708, ptr @.bnd2, 1
  br label %L195
L195:
  br label %L190
L193:
  %t710 = getelementptr [45 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.711 = insertvalue {ptr, ptr} undef, ptr %t710, 0
  %fat.712 = insertvalue {ptr, ptr} %fat.data.711, ptr @.bnd3, 1
  br label %L196
L196:
  br label %L190
L190:
  %t713 = phi {ptr, ptr} [ %fat, %L194 ], [ %fat.709, %L195 ], [ %fat.712, %L196 ]
  %t714 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t713)
  call void @__ada_pend_message({ptr, ptr} %t714)
  %t715 = ptrtoint ptr @__exc.sparrow__http__bodies__body_error to i64
  call void @__ada_raise(i64 %t715)  ; raise statement
  unreachable
L189:
  br label %L187
  ; -- END IF
L187:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Read_All
  ; [sparrow-http-bodies.adb:56:4]
; ============================================================
define {ptr, ptr} @sparrow__http__bodies__read_all_s2977679644(ptr nonnull readonly dereferenceable(1651) %p0, i32 %p1) personality ptr @__ada_personality {
entry:
  %max_length_s12648 = alloca i32
  %whole_s12674 = alloca [21 x i8], align 8  ; record type
  %part_s12675 = alloca [16384 x i8], align 4
  %last_s12676 = alloca i32
  %t19 = alloca ptr
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.24 = alloca { ptr, i64, i64 }
  %t30 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t32 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.171 = alloca { ptr, i64, i64 }
  %result_s12677 = alloca {ptr, ptr}
  %t200 = alloca [220 x i8]  ; what a bare raise raises again
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L198, label %L197, !prof !1  ; stack extent probe
L197:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L198
L198:
  %request_s12647 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %max_length_s12648
  ; [sparrow-http-bodies.adb:58:7]
  ; VAR Whole : ptr
  %t5 = getelementptr i8, ptr %whole_s12674, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 21, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %whole_s12674, i64 0
  %t7 = add i32 0, 0
  %t10 = icmp sge i32 %t7, 0
  %t11 = icmp sle i32 %t7, 2147483647
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L200, label %L199, !prof !1
L199:
  br label %L201
L201:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L200:
  %t14 = getelementptr i8, ptr %t6, i64 16  ; Length default
  store i32 %t7, ptr %t14
  %t16 = getelementptr i8, ptr %t6, i64 20  ; Overflowed default
  store i8 0, ptr %t16
  %t17 = getelementptr i8, ptr %t6, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t17  ; access default = null
  ; [sparrow-http-bodies.adb:59:7]
  ; VAR Part : ptr
  ; [sparrow-http-bodies.adb:60:7]
  ; VAR Last : i32
  ; -- setup exception handler for statement part
  %t18 = call ptr @__ada_master_current()
  store ptr %t18, ptr %t19
  br label %L203
L205:
  %t20 = load ptr, ptr %t19
  call void @__ada_master_unwind(ptr %t20)
  br label %L204
L203:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-http-bodies.adb:62:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L207
  ; -- loop header (L207)
L207:
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  br label %L208
  ; -- loop body (L208)
L208:
  %ss.mark.entry.25 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.25, ptr %ss.mark.24
  ; [sparrow-http-bodies.adb:63:10]
  ; CALL Read
  ; apply Read (procedure)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %part_s12675, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  store {ptr, ptr} %fat, ptr %t30
  %t33 = load i32, ptr %last_s12676
  store i32 %t33, ptr %t32  ; copy-in
  invoke void @sparrow__http__bodies__read_s2377032100(ptr %request_s12647, ptr %t30, ptr %t32)
          to label %L210 unwind label %L206
L210:
  %t34 = load i32, ptr %t32  ; copy-out
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L212, label %L211, !prof !1
L211:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  %t41 = inttoptr i64 %t40 to ptr
  store ptr %t41, ptr @__current_exception  ; bound check
  %t42 = load ptr, ptr @__pending_detail
  store ptr %t42, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L205
L212:
  store i32 %t34, ptr %last_s12676  ; OUT param copy-back
  ; [sparrow-http-bodies.adb:64:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t43 = load i32, ptr %last_s12676
  %t44 = add i32 0, 1  ; First'FIRST(1)
  %t45 = icmp slt i32 %t43, %t44
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L209, label %L213
L213:
  ; [sparrow-http-bodies.adb:65:10]
  ; IF statement
  ; -- evaluate condition
  %t49 = getelementptr i8, ptr %whole_s12674, i64 16  ; field
  %t50 = load i32, ptr %t49  ; .Length
  %t51 = load i32, ptr %last_s12676
  %t53 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t50, i32 %t51)
  %t54 = extractvalue {i32, i1} %t53, 0
  %t55 = extractvalue {i32, i1} %t53, 1
  br i1 %t55, label %L215, label %L216, !prof !0
L215:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  %t57 = inttoptr i64 %t56 to ptr
  store ptr %t57, ptr @__current_exception  ; arithmetic overflow
  %t58 = load ptr, ptr @__pending_detail
  store ptr %t58, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L205
L216:
  %t59 = load i32, ptr %max_length_s12648, !range !8
  %t60 = icmp sgt i32 %t54, %t59
  %t61 = zext i1 %t60 to i8
  %t62 = icmp ne i8 %t61, 0
  br i1 %t62, label %L217, label %L218  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L217:
  ; [sparrow-http-bodies.adb:66:13]
  ; CALL Free
  ; apply Free (procedure)
  invoke void @sparrow__buffers__free_s2642611327(ptr %whole_s12674)
          to label %L219 unwind label %L206
L219:
  ; [sparrow-http-bodies.adb:67:13]
  ; RAISE sparrow__http__bodies__body_error
  ; apply To_String (function)
  %t64 = getelementptr [24 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr @.bnd5, 1
  ; apply Image (function)
  ; apply Long (type conversion)
  %t67 = load i32, ptr %max_length_s12648, !range !8
  ; bound check omitted: the operands confine the value to Long
  %t68 = sext i32 %t67 to i64
  %t69 = invoke {ptr, ptr} @sparrow__strings__image_s3903280918(i64 %t68)
          to label %L220 unwind label %L206
L220:
  %t70 = getelementptr [6 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.71 = insertvalue {ptr, ptr} undef, ptr %t70, 0
  %fat.72 = insertvalue {ptr, ptr} %fat.data.71, ptr @.bnd6, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.66, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.66, 0
  %a.bounds.79 = extractvalue {ptr, ptr} %t69, 1
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.81 = load i32, ptr %a1.first.addr.80
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.83 = load i32, ptr %a1.last.addr.82
  %a.data.84 = extractvalue {ptr, ptr} %t69, 0
  %a.bounds.85 = extractvalue {ptr, ptr} %fat.72, 1
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.89 = load i32, ptr %a1.last.addr.88
  %a.data.90 = extractvalue {ptr, ptr} %fat.72, 0
  %t91 = sext i32 %a1.first to i64
  %t92 = sext i32 %a1.last to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t97 = sext i32 %a1.first.81 to i64
  %t98 = sext i32 %a1.last.83 to i64
  %t99 = sub i64 %t98, %t97
  %t100 = add i64 %t99, 1
  %t101 = icmp sgt i64 %t97, %t98
  %t102 = select i1 %t101, i64 0, i64 %t100
  %t103 = add i64 %t96, %t102
  %t104 = sext i32 %a1.first.87 to i64
  %t105 = sext i32 %a1.last.89 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %t110 = add i64 %t103, %t109
  %t111 = icmp eq i64 %t96, 0
  %t112 = select i1 %t111, i32 %a1.first.81, i32 %a1.first  ; result low (null-left → right's low)
  %t113 = icmp eq i64 %t103, 0
  %t114 = select i1 %t113, i32 %a1.first.87, i32 %t112  ; result low (null-left → right's low)
  %t115 = sext i32 %t114 to i64
  %t116 = add i64 %t115, %t110
  %t117 = sub i64 %t116, 1  ; low + total_len - 1
  %t118 = sext i32 %a1.last.89 to i64
  %t119 = select i1 %t113, i64 %t118, i64 %t117  ; result high (null-left → right's high)
  %t120 = icmp ne i64 %t110, 0
  %t122 = sext i32 2147483647 to i64
  %t123 = icmp sgt i64 %t119, %t122
  %t124 = and i1 %t123, %t120  ; upper-bound check (non-null result)
  br i1 %t124, label %L221, label %L222, !prof !0
L221:
  %t125 = ptrtoint ptr @__exc.constraint_error to i64
  %t126 = inttoptr i64 %t125 to ptr
  store ptr %t126, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t127 = load ptr, ptr @__pending_detail
  store ptr %t127, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L205
L222:
  %a.block.bytes = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.129 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L223 unwind label %L206
L223:
  %a.data.130 = getelementptr i8, ptr %a.bounds.129, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.130, ptr %a.data, i64 %t96, i1 false)
  %t131 = getelementptr i8, ptr %a.data.130, i64 %t96
  call void @llvm.memcpy.p0.p0.i64(ptr %t131, ptr %a.data.84, i64 %t102, i1 false)
  %t132 = add i64 %t96, %t102  ; past operand 2
  %t133 = getelementptr i8, ptr %a.data.130, i64 %t132
  call void @llvm.memcpy.p0.p0.i64(ptr %t133, ptr %a.data.90, i64 %t109, i1 false)
  %t134 = trunc i64 %t119 to i32
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  store i32 %t114, ptr %a1.first.addr.135
  %a1.last.addr.136 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  store i32 %t134, ptr %a1.last.addr.136
  %fat.data.137 = insertvalue {ptr, ptr} undef, ptr %a.data.130, 0
  %fat.138 = insertvalue {ptr, ptr} %fat.data.137, ptr %a.bounds.129, 1
  %t139 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.138)
          to label %L224 unwind label %L206
L224:
  call void @__ada_pend_message({ptr, ptr} %t139)
  %t140 = ptrtoint ptr @__exc.sparrow__http__bodies__body_error to i64
  %t141 = inttoptr i64 %t140 to ptr
  store ptr %t141, ptr @__current_exception  ; raise statement
  %t142 = load ptr, ptr @__pending_detail
  store ptr %t142, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L205
L218:
  br label %L214
  ; -- END IF
L214:
  ; [sparrow-http-bodies.adb:69:10]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Part (symbol)
  %t145 = add i32 0, 1
  %t146 = load i32, ptr %last_s12676
  %t149 = icmp slt i32 %t145, 1
  %t150 = icmp sgt i32 %t145, 16384
  %t151 = or i1 %t149, %t150
  %t152 = icmp slt i32 %t146, 1
  %t153 = or i1 %t151, %t152
  %t154 = icmp sgt i32 %t146, 16384
  %t155 = or i1 %t153, %t154
  %t156 = icmp sle i32 %t145, %t146
  %t157 = and i1 %t155, %t156
  br i1 %t157, label %L225, label %L226, !prof !0
L225:
  %t158 = ptrtoint ptr @__exc.constraint_error to i64
  %t159 = inttoptr i64 %t158 to ptr
  store ptr %t159, ptr @__current_exception  ; slice bound outside array
  %t160 = load ptr, ptr @__pending_detail
  store ptr %t160, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L205
L226:
  %t161 = sub i32 %t145, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %part_s12675, i32 %t161  ; &A (slice'FIRST)
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t145, ptr %a1.first.addr.164
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t146, ptr %a1.last.addr.165
  %fat.data.166 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.167 = insertvalue {ptr, ptr} %fat.data.166, ptr %a.bounds.slot, 1
  invoke void @sparrow__buffers__append_s3228682939(ptr %whole_s12674, {ptr, ptr} %fat.167)
          to label %L227 unwind label %L206
L227:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.24
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.169 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.169)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L207
  ; -- END LOOP (L209)
L209:
  %ss.mark.held.170 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.170)  ; secondary stack master left
  ; [sparrow-http-bodies.adb:71:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.172 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.172, ptr %ss.mark.171
  ; [sparrow-http-bodies.adb:71:14]
  ; CONST Result : {ptr, ptr}
  ; apply Content (function)
  %t174 = invoke {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %whole_s12674)
          to label %L228 unwind label %L206
L228:
  store {ptr, ptr} %t174, ptr %result_s12677  ; the object IS the result
  ; [sparrow-http-bodies.adb:72:10]
  ; CALL Free
  ; apply Free (procedure)
  invoke void @sparrow__buffers__free_s2642611327(ptr %whole_s12674)
          to label %L229 unwind label %L206
L229:
  ; [sparrow-http-bodies.adb:71:7]
  ; RETURN from Read_All
  %t176 = load {ptr, ptr}, ptr %result_s12677
  %a.data.177 = extractvalue {ptr, ptr} %t176, 0
  %a.bounds.178 = extractvalue {ptr, ptr} %t176, 1
  %a1.first.addr.179 = getelementptr inbounds i32, ptr %a.bounds.178, i32 0
  %a1.first.180 = load i32, ptr %a1.first.addr.179
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.178, i32 1
  %a1.last.182 = load i32, ptr %a1.last.addr.181
  %t183 = sext i32 %a1.first.180 to i64
  %t184 = sext i32 %a1.last.182 to i64
  %t185 = sub i64 %t184, %t183
  %t186 = add i64 %t185, 1
  %t187 = icmp sgt i64 %t183, %t184
  %t188 = select i1 %t187, i64 0, i64 %t186
  %t189 = mul i64 %t188, 1
  %a.block.bytes.190 = add i64 %t189, 8  ; bounds and elements together
  %a.bounds.191 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.190)
          to label %L230 unwind label %L206
L230:
  %a.data.192 = getelementptr i8, ptr %a.bounds.191, i64 8
  %a.bounds.193 = extractvalue {ptr, ptr} %t176, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.191, ptr %a.bounds.193, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.192, ptr %a.data.177, i64 %t189, i1 false)
  %fat.data.194 = insertvalue {ptr, ptr} undef, ptr %a.data.192, 0
  %fat.195 = insertvalue {ptr, ptr} %fat.data.194, ptr %a.bounds.191, 1
  ret {ptr, ptr} %fat.195
  ; -- normal exit: leave the protected frame
L206:
  %t196 = landingpad { ptr, i32 }
          cleanup
  br label %L205
L204:
  ; -- EXCEPTION handler entry (L204)
  %t197 = call i64 @__ada_current_exception()
  %t198 = ptrtoint ptr @__exc.sparrow__http__bodies__body_error to i64
  %t199 = icmp eq i64 %t197, %t198
  br i1 %t199, label %L232, label %L231
L232:
  call void @__ada_occurrence_capture(ptr %t200)  ; the occurrence this handler handles
  ; [sparrow-http-bodies.adb:76:10]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %whole_s12674)
  ; [sparrow-http-bodies.adb:77:10]
  call void @__ada_reraise_occurrence(ptr %t200)  ; the occurrence its handler handles
  unreachable
L231:
  call void @__ada_reraise()
  unreachable
L202:
  br label %L233
L233:
  %t202 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t202)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Declared_Length
  ; [sparrow-http-bodies.adb:80:4]
; ============================================================
define i64 @sparrow__http__bodies__declared_length_s3490476068(ptr nonnull readonly dereferenceable(1651) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %text_s12679 = alloca {ptr, ptr}
  %t48 = alloca i1  ; whether the elements agree
  %t88 = alloca i1  ; whether the elements agree
  %t134 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L235, label %L234, !prof !1  ; stack extent probe
L234:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L235
L235:
  %request_s12678 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-bodies.adb:81:7]
  ; CONST Text : {ptr, ptr}
  ; apply Header (function)
  %t8 = getelementptr [14 x i8], ptr @.str8, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd7, 1
  %t11 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12678, {ptr, ptr} %fat)
  store {ptr, ptr} %t11, ptr %text_s12679  ; the object IS the result
  ; [sparrow-http-bodies.adb:83:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Header (function)
  %t13 = getelementptr [17 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.14 = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat.15 = insertvalue {ptr, ptr} %fat.data.14, ptr @.bnd8, 1
  %t16 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12678, {ptr, ptr} %fat.15)
  %t17 = getelementptr [0 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.18 = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat.19 = insertvalue {ptr, ptr} %fat.data.18, ptr @.bnd9, 1
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %a.bounds.31 = extractvalue {ptr, ptr} %fat.19, 1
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
  %a.data = extractvalue {ptr, ptr} %t16, 0
  %a.data.44 = extractvalue {ptr, ptr} %fat.19, 0
  %t45 = icmp eq i64 %t30, 0
  %t46 = icmp eq i64 %t41, 0
  %t47 = and i1 %t45, %t46
  store i1 %t42, ptr %t48
  br i1 %t42, label %L237, label %L238
L237:
  %t49 = call i32 @memcmp (ptr %a.data, ptr %a.data.44, i64 %t30)
  %t50 = icmp eq i32 %t49, 0
  store i1 %t50, ptr %t48
  br label %L238
L238:
  %t51 = load i1, ptr %t48
  %t52 = or i1 %t47, %t51
  %t53 = xor i1 %t52, 1
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br label %Lorelse_check241
Lorelse_check241:
  br i1 %t55, label %Lorelse_done240, label %Lorelse_right239
Lorelse_right239:
  %t56 = load {ptr, ptr}, ptr %text_s12679
  %t57 = getelementptr [0 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %t57, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr @.bnd10, 1
  %a.bounds.60 = extractvalue {ptr, ptr} %t56, 1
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
  %a.bounds.71 = extractvalue {ptr, ptr} %fat.59, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %t76 = sext i32 %a1.first.73 to i64
  %t77 = sext i32 %a1.last.75 to i64
  %t78 = sub i64 %t77, %t76
  %t79 = add i64 %t78, 1
  %t80 = icmp sgt i64 %t76, %t77
  %t81 = select i1 %t80, i64 0, i64 %t79
  %t82 = icmp eq i64 %t70, %t81
  %a.data.83 = extractvalue {ptr, ptr} %t56, 0
  %a.data.84 = extractvalue {ptr, ptr} %fat.59, 0
  %t85 = icmp eq i64 %t70, 0
  %t86 = icmp eq i64 %t81, 0
  %t87 = and i1 %t85, %t86
  store i1 %t82, ptr %t88
  br i1 %t82, label %L242, label %L243
L242:
  %t89 = call i32 @memcmp (ptr %a.data.83, ptr %a.data.84, i64 %t70)
  %t90 = icmp eq i32 %t89, 0
  store i1 %t90, ptr %t88
  br label %L243
L243:
  %t91 = load i1, ptr %t88
  %t92 = or i1 %t87, %t91
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br label %Lorelse_merge244
Lorelse_merge244:
  br label %Lorelse_done240
Lorelse_done240:
  %t95 = phi i1 [ true, %Lorelse_check241 ], [ %t94, %Lorelse_merge244 ]
  %t96 = zext i1 %t95 to i8
  %t97 = icmp ne i8 %t96, 0
  br i1 %t97, label %L245, label %L246  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L245:
  ; [sparrow-http-bodies.adb:84:10]
  ; RETURN from Declared_Length
  ; [sparrow-http-bodies.adb:84:18]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Header (function)
  %t99 = getelementptr [17 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.100 = insertvalue {ptr, ptr} undef, ptr %t99, 0
  %fat.101 = insertvalue {ptr, ptr} %fat.data.100, ptr @.bnd11, 1
  %t102 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12678, {ptr, ptr} %fat.101)
  %t103 = getelementptr [0 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.104 = insertvalue {ptr, ptr} undef, ptr %t103, 0
  %fat.105 = insertvalue {ptr, ptr} %fat.data.104, ptr @.bnd12, 1
  %a.bounds.106 = extractvalue {ptr, ptr} %t102, 1
  %a1.first.addr.107 = getelementptr inbounds i32, ptr %a.bounds.106, i32 0
  %a1.first.108 = load i32, ptr %a1.first.addr.107
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.106, i32 1
  %a1.last.110 = load i32, ptr %a1.last.addr.109
  %t111 = sext i32 %a1.first.108 to i64
  %t112 = sext i32 %a1.last.110 to i64
  %t113 = sub i64 %t112, %t111
  %t114 = add i64 %t113, 1
  %t115 = icmp sgt i64 %t111, %t112
  %t116 = select i1 %t115, i64 0, i64 %t114
  %a.bounds.117 = extractvalue {ptr, ptr} %fat.105, 1
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.117, i32 0
  %a1.first.119 = load i32, ptr %a1.first.addr.118
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.117, i32 1
  %a1.last.121 = load i32, ptr %a1.last.addr.120
  %t122 = sext i32 %a1.first.119 to i64
  %t123 = sext i32 %a1.last.121 to i64
  %t124 = sub i64 %t123, %t122
  %t125 = add i64 %t124, 1
  %t126 = icmp sgt i64 %t122, %t123
  %t127 = select i1 %t126, i64 0, i64 %t125
  %t128 = icmp eq i64 %t116, %t127
  %a.data.129 = extractvalue {ptr, ptr} %t102, 0
  %a.data.130 = extractvalue {ptr, ptr} %fat.105, 0
  %t131 = icmp eq i64 %t116, 0
  %t132 = icmp eq i64 %t127, 0
  %t133 = and i1 %t131, %t132
  store i1 %t128, ptr %t134
  br i1 %t128, label %L248, label %L249
L248:
  %t135 = call i32 @memcmp (ptr %a.data.129, ptr %a.data.130, i64 %t116)
  %t136 = icmp eq i32 %t135, 0
  store i1 %t136, ptr %t134
  br label %L249
L249:
  %t137 = load i1, ptr %t134
  %t138 = or i1 %t133, %t137
  %t139 = xor i1 %t138, 1
  %t140 = zext i1 %t139 to i8
  %t141 = icmp ne i8 %t140, 0
  br i1 %t141, label %L250, label %L251  ; IF expression condition
L250:
  %t142 = add i32 0, 1
  %t145 = sub nsw i32 0, %t142  ; wrapping here is erroneous or impossible
  %t146 = sext i32 %t145 to i64
  br label %L252
L252:
  br label %L247
L251:
  %t147 = add i32 0, 0
  %t148 = sext i32 %t147 to i64
  br label %L253
L253:
  br label %L247
L247:
  %t149 = phi i64 [ %t146, %L252 ], [ %t148, %L253 ]
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t149
L246:
  br label %L236
  ; -- END IF
L236:
  ; [sparrow-http-bodies.adb:86:7]
  ; RETURN from Declared_Length
  ; apply Value (function)
  %t151 = load {ptr, ptr}, ptr %text_s12679
  %t152 = call i64 @sparrow__strings__value_s3864825756({ptr, ptr} %t151)
  ; bound check omitted: the operands confine the value to Long
  %ss.mark.held.153 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.153)  ; leaving every secondary stack master
  ret i64 %t152
}


; Package body elaboration
define void @sparrow__http__bodies___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__bodies__read_s2377032100.elab  ; Read body elaborated
  store i1 true, ptr @sparrow__http__bodies__read_all_s2977679644.elab  ; Read_All body elaborated
  store i1 true, ptr @sparrow__http__bodies__declared_length_s3490476068.elab  ; Declared_Length body elaborated
  store i1 true, ptr @sparrow__http__bodies.elab  ; Bodies body elaborated
  ret void
}


; String constants
@sparrow__http__bodies.elab = linkonce_odr global i1 false
@sparrow__http__bodies__read_s2377032100.elab = linkonce_odr global i1 false
@sparrow__http__bodies__read_all_s2977679644.elab = linkonce_odr global i1 false
@sparrow__http__bodies__declared_length_s3490476068.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [68 x i8] c"the route's body is not streamed: add it with Body_Mode => Streamed\00", align 2
@.str2 = private unnamed_addr constant [41 x i8] c"no server is reading this request's body\00", align 2
@__ada_pool.sparrow__http__delivery__job_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__delivery__job_access
@.str3 = private unnamed_addr constant [40 x i8] c"the client sent a malformed chunked body", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 40]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [50 x i8] c"the body is longer than Limits.Max_Streamed_Length", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 50]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [45 x i8] c"the client left before sending the whole body", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 45]  ; static bounds for 1 dims
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 16384]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [24 x i8] c"the body is longer than ", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [6 x i8] c" bytes", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [14 x i8] c"Content-Length", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [17 x i8] c"Transfer-Encoding", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [17 x i8] c"Transfer-Encoding", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L795, label %L794, !prof !1  ; stack extent probe
L794:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L795
L795:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L797, label %L796, !prof !1
L796:
  br label %L798
L798:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L797:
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
declare i128 @sparrow__http__requests__connection_s3804695972(ptr nonnull readonly dereferenceable(1651))  ; SEPARATE-boundary callee
declare i8 @sparrow__http__requests__body_streamed_s3092824268(ptr nonnull readonly dereferenceable(1651))  ; SEPARATE-boundary callee
@sparrow__http__no_trace = external global [133 x i8]  ; SEPARATE-boundary data
@sparrow__http__no_connection = external global [16 x i8]  ; SEPARATE-boundary data
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})  ; SEPARATE-boundary callee
!7 = !{i32 0, i32 -2147483648}
!8 = !{i32 1, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
