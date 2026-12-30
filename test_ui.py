"""Clicks through the app in demo mode (no Supabase needed)."""
import os, sys, pathlib
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
errors, fails = [], 0

def check(label, cond):
    global fails
    fails += not cond
    print(('PASS ' if cond else 'FAIL ') + label)

with sync_playwright() as p:
    b = p.chromium.launch(executable_path='/usr/bin/google-chrome' if os.path.exists('/usr/bin/google-chrome') else None)
    page = b.new_page(viewport={'width': 390, 'height': 844}, accept_downloads=True)
    page.set_default_timeout(6000)
    page.on('pageerror', lambda e: errors.append(str(e)))
    page.route('http*://**', lambda r: r.abort())   # offline: demo mode needs no CDN
    page.goto((ROOT / 'index.html').as_uri())

    def login(n):
        page.click(f'[data-arg="u{n}"]')
        page.wait_for_selector('.hero')
    def go(h):
        page.evaluate(f'location.hash="{h}"'); page.wait_for_timeout(200)
    def yes():
        page.click('dialog button[value="yes"]'); page.wait_for_timeout(300)
    def logout():
        go('#/profile'); page.click('[data-act="logout"]'); page.wait_for_selector('.auth')
    def has(t):
        return t in page.inner_text('main')
    def no_overflow(name):
        check(f'{name} fits phone width', page.evaluate('document.documentElement.scrollWidth <= innerWidth'))

    login(1); no_overflow('home')
    go('#/report/found')
    page.fill('[name=name]', '<img src=x onerror=alert(1)> Wallet')
    page.select_option('[name=category_id]', '3')
    page.fill('[name=description]', 'Brown wallet')
    page.fill('[name=secret]', 'Bus pass inside')
    page.fill('[name=location]', 'Library')
    no_overflow('report form')
    page.click('#itemForm button'); page.wait_for_selector('.detail')
    url = page.evaluate('location.hash')
    check('report created with ID', has('LOOP-00005'))
    check('user text is not run as HTML', page.locator('.detail h1 img').count() == 0)
    logout(); login(2); go(url)
    check('private details hidden from others', not has('Bus pass inside'))
    page.fill('[name=proof]', 'There is a bus pass in the side pocket')
    page.click('#claimForm button'); page.wait_for_timeout(300)
    check('claim submitted', has('Claim pending'))
    logout(); login(1); go(url)
    page.click('[data-act=approve]'); yes()
    check('claim approved', has('Claim approved'))
    page.click('[data-act=undo]'); yes()
    check('undo restores pending', page.locator('[data-act=approve]').count() == 1)
    page.click('[data-act=approve]'); yes()
    page.click('[data-arg=handover]'); yes()
    check('handed over', has('Handed over'))
    logout(); login(2); go(url)
    page.click('[data-arg=confirm]'); yes()
    check('owner confirms recovery', has('Recovered'))
    go('#/dashboard/recovered'); check('dashboard shows recovered item', page.locator('.card').count() == 1); no_overflow('dashboard')
    go('#/found'); page.fill('[name=q]', 'keys'); check('search works', page.locator('.card').count() == 1)
    page.fill('[name=q]', 'zzzz'); check('empty state', has('No matching items'))
    go('#/admin'); check('student blocked from admin', has('Admins only'))
    logout(); login(3); go('#/admin')
    check('admin panel loads', has('Suspicious listings')); no_overflow('admin')
    with page.expect_download() as d:
        page.click('[data-act=csv]')
    check('CSV export', 'LOOP-00005' in open(d.value.path(), encoding='utf-8-sig').read())
    logout(); login(1); go('#/profile')
    with page.expect_download() as d:
        page.click('[data-act=backup]')
    check('JSON backup', '"app": "LOOP"' in open(d.value.path()).read())
    go('#/home'); page.screenshot(path=str(ROOT.parent / 'home.png'))
    go('#/item/i2'); page.screenshot(path=str(ROOT.parent / 'item.png'))
    b.close()

check('no JavaScript errors', not errors)
for e in errors: print('  ', e)
print(f'\n{fails} failure(s)')
sys.exit(1 if fails else 0)
