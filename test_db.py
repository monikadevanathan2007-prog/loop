"""Runs schema.sql on a throwaway PostgreSQL and checks the security rules."""
import os, subprocess, tempfile, shutil, sys, glob

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = sorted(glob.glob('/usr/lib/postgresql/*/bin'))[-1]
tmp = tempfile.mkdtemp()
os.chmod(tmp, 0o777)
as_pg = ['runuser', '-u', 'postgres', '--'] if os.geteuid() == 0 else []

def run(*a):
    subprocess.run(as_pg + list(a), check=True, capture_output=True, cwd=tmp)

run(f'{BIN}/initdb', '-D', f'{tmp}/db', '-U', 'postgres')
run(f'{BIN}/pg_ctl', '-D', f'{tmp}/db', '-o', f'-k {tmp} -p 5499 -c listen_addresses=', '-l', f'{tmp}/log', '-w', 'start')

def psql(sql, user=None):
    if user:
        sql = f"set role authenticated; set request.jwt.claim.sub = '{user}';\n{sql}"
    r = subprocess.run(['psql', '-h', tmp, '-p', '5499', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-qtA'],
                       input=sql, capture_output=True, text=True)
    return r.returncode == 0, (r.stdout if r.returncode == 0 else r.stderr).strip()

fails = 0
def check(label, cond, detail=''):
    global fails
    fails += not cond
    print(('PASS ' if cond else 'FAIL ') + label + ('' if cond else f'  -> {detail}'))

def ok(label, sql, user, expect=None):
    good, out = psql(sql, user)
    check(label, good and (expect is None or out == expect), out)
    return out

def denied(label, sql, user):
    good, out = psql(sql, user)
    check(label, not good, 'was allowed: ' + out)

try:
    for f in (f'{HERE}/stub.sql', f'{HERE}/../supabase/schema.sql'):
        good, out = psql(open(f).read())
        if not good:
            sys.exit(f'{f} failed:\n{out}')
    A, B, C, D = (f'00000000-0000-0000-0000-00000000000{n}' for n in 'abcd')
    for u, n in ((A, 'Asha'), (B, 'Bala'), (C, 'Charu'), (D, 'Admin')):
        psql(f"insert into auth.users values ('{u}','{n}@x.in','{{\"full_name\":\"{n}\",\"role\":\"admin\"}}')")
    ok('signup metadata cannot grant admin', f"select role from profiles where id='{A}'", A, 'student')
    psql(f"update profiles set role='admin' where id='{D}'")

    add = lambda kind, name: (f"insert into items(item_type,name,category_id,description,location,event_date) "
                              f"values('{kind}','{name}',3,'Brown leather one','Library',current_date - 1) returning id")
    item = ok('student reports a found item', add('found', 'Wallet'), A)
    denied('duplicate report blocked', add('found', ' wallet '), A)
    denied('future date blocked', add('found', 'Keys').replace('current_date - 1', 'current_date + 3'), A)
    denied('user cannot set status on insert', "insert into items(item_type,name,category_id,description,location,event_date,status) values('lost','Bag',7,'Black bag','Lab',current_date,'recovered')", A)
    denied('user cannot edit status directly', f"update items set status='recovered' where id='{item}'", A)
    denied('user cannot make themselves admin', f"update profiles set role='admin' where id='{B}'", B)
    psql(f"insert into item_secrets values('{item}','Has a blue sticker inside')", A)
    ok('others cannot read private details', 'select count(*) from item_secrets', B, '0')
    ok('owner can read private details', 'select count(*) from item_secrets', A, '1')
    psql(f"update item_secrets set details='x' where item_id='{item}'", B)
    ok('others cannot change private details', 'select details from item_secrets', A, 'Has a blue sticker inside')
    good, out = psql('set role anon; select * from items')
    check('logged-out visitor cannot read items', not good, out)

    psql(f"update private_contacts set whatsapp='919876543210', allow_whatsapp=true where user_id='{A}'", A)
    ok('phone numbers are not readable by others', f"select count(*) from private_contacts where user_id='{A}'", B, '0')
    denied('no number when listing is claim-only', f"select get_contact('{item}','{A}')", B)

    denied('cannot claim own item', f"select submit_claim('{item}','it is mine honestly')", A)
    cb = ok('B claims', f"select submit_claim('{item}','Blue sticker inside the flap')", B)
    cc = ok('C claims', f"select submit_claim('{item}','I think it has a red card')", C)
    ok('status becomes claim_pending', f"select status from items where id='{item}'", A, 'claim_pending')
    ok("C cannot see B's proof", 'select count(*) from claims', C, '1')
    denied('claimant cannot approve', f"select decide_claim('{cb}',true)", B)
    denied('claim table cannot be edited directly', f"update claims set status='approved' where id='{cb}'", B)
    ok('finder approves B', f"select decide_claim('{cb}',true)", A)
    ok('other claim auto-rejected', f"select status from claims where id='{cc}'", A, 'rejected')
    ok('finder can undo', f"select undo_status('{item}')", A)
    ok('undo restores both claims', "select string_agg(status, ',') from claims", A, 'pending,pending')
    ok('approve again', f"select decide_claim('{cb}',true)", A)
    ok('approved claimant gets consented number', f"select get_contact('{item}','{A}')", B, '919876543210')
    denied('rejected claimant gets no number', f"select get_contact('{item}','{A}')", C)
    denied('claimant cannot mark handover of a found item', f"select change_status('{item}','handover')", B)
    ok('finder hands over', f"select change_status('{item}','handover')", A)
    denied('finder cannot confirm receipt', f"select change_status('{item}','confirm')", A)
    ok('owner confirms', f"select change_status('{item}','confirm')", B)
    ok('recovered', f"select status from items where id='{item}'", A, 'recovered')
    denied('stranger cannot close', f"select change_status('{item}','close')", C)

    lost = ok('B reports a lost item', add('lost', 'Earphones'), B)
    fc = ok('C says they found it', f"select submit_claim('{lost}','Found them near the canteen')", C)
    ok('owner accepts', f"select decide_claim('{fc}',true)", B)
    ok('finder (claimant) hands over', f"select change_status('{lost}','handover')", C)
    ok('owner confirms', f"select change_status('{lost}','confirm')", B)

    denied('student cannot list users', 'select 1/count(*) from admin_users()', A)
    ok('admin lists users', 'select count(*) from admin_users()', D, '4')
    ok('admin hides a listing', f"select admin_set_hidden('{lost}',true)", D)
    ok('hidden listing is invisible', f"select count(*) from items where id='{lost}'", A, '0')
    ok('admin suspends C', f"select admin_set_user('{C}','student',true)", D)
    ok('suspended user sees no listings', 'select count(*) from items', C, '0')
    denied('suspended user cannot post', add('lost', 'Bottle'), C)

    psql("insert into colleges(name,email_domain) values('Other','other.edu')")
    psql("insert into auth.users values('00000000-0000-0000-0000-00000000000e','z@other.edu','{}')")
    ok('another college sees nothing', 'select count(*) from items', '00000000-0000-0000-0000-00000000000e', '0')
finally:
    run(f'{BIN}/pg_ctl', '-D', f'{tmp}/db', 'stop')
    shutil.rmtree(tmp, ignore_errors=True)
print(f'\n{fails} failure(s)')
sys.exit(1 if fails else 0)
