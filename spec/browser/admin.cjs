const {chromium} = require('playwright-core')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const config = Object.fromEntries(fs.readFileSync('.env.platform','utf8').trim().split('\n').map(line=>line.split('=')))
async function verify(){
  const browser=await chromium.launch({executablePath:process.env.CHROME_BIN || '/usr/bin/google-chrome'})
  try {
    const origin='http://127.0.0.1:3000'
    const page=await browser.newPage({httpCredentials:{origin,username:config.ADMIN_USERNAME,password:config.ADMIN_PASSWORD}})
    const errors=[]
    page.on('pageerror',err=>errors.push(err.name))
    const response=await page.goto(origin+'/admin/overview')
    assert.equal(response.status(),200)
    await page.locator('canvas:visible').first().waitFor()
    await page.waitForFunction(()=>document.querySelector('canvas[aria-label]').getContext('2d').getImageData(0,93,1,1).data[3]>0)
    await page.keyboard.press('Control+k')
    assert.equal(await page.evaluate(()=>document.activeElement.id),'lookup')
    await page.keyboard.press('Escape')
    await page.keyboard.press('/')
    assert.equal(await page.evaluate(()=>document.activeElement.id),'lookup')
    await page.keyboard.press('Escape')
    const nav=page.locator('nav')
    const image=await nav.screenshot({animations:'disabled'})
    const path='tmp/browser/navigation.png'
    if(process.env.UPDATE_VISUAL==='1')fs.writeFileSync(path,image)
    if(fs.existsSync(path))assert.ok(image.equals(fs.readFileSync(path)), 'Navigation visual regression')
    await page.reload()
    assert.ok(image.equals(await nav.screenshot({animations:'disabled'})), 'Navigation changed on refresh')
    await page.locator('#theme').click()
    const links=await page.locator('nav a').evaluateAll(links=>links.map(a=>a.href))
    assert.ok(links.length>=15)
    for(const link of links){
      assert.equal(new URL(link).origin,origin)
      assert.equal((await page.goto(link)).status(),200)
      assert.ok(await page.locator('body.dark').count())
    }
    await page.getByRole('link',{name:'Keys',exact:true}).click()
    await page.getByRole('button',{name:'Issue'}).waitFor()
    await page.setViewportSize({width:375,height:750})
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth),false)
    await page.locator('#refresh').click()
    await page.waitForLoadState()
    assert.equal(await page.locator('h1').textContent(),'Keys')
    assert.deepEqual(errors,[])
    console.log('Verified live data, theme, mobile layout and',links.length,'admin pages')
  }finally{await browser.close()}
}
verify().catch(err=>{console.error(err.name,err.stack.split('\n').filter(line=>line.includes('admin.cjs')).join(' '));process.exitCode=1})
