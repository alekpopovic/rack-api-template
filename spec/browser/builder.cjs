const {chromium}=require('playwright-core')
const assert=require('node:assert/strict')
const fs=require('node:fs')
const path=require('node:path')
const {execFileSync:run}=require('node:child_process')
async function check(){
  const browser=await chromium.launch({executablePath:process.env.CHROME_BIN || '/usr/bin/google-chrome'})
  const work=fs.mkdtempSync(path.resolve('tmp/project-'))
  try{
    const page=await browser.newPage()
    const errors=[]
    page.on('pageerror',err=>errors.push(err.message))
    await page.route('**/*',route=>{
      const url=new URL(route.request().url())
      const asset=url.pathname.slice('/builder/'.length)||'index.html'
      if(url.origin!=='http://localhost'||!url.pathname.startsWith('/builder/')||asset.includes('..'))return route.abort()
      return route.fulfill({path:'tmp/site/builder/'+asset})
    })
    await page.goto('http://localhost/builder/')
    await page.getByLabel('Import OpenAPI 3 schemas').setInputFiles({name:'api.yaml',mimeType:'text/yaml',buffer:Buffer.from('openapi: 3.0.3\ncomponents: {schemas: {Book: {properties: {title: {type: string}}}}}')})
    await page.getByText('books',{exact:true}).first().waitFor()
    await page.getByRole('button',{name:'Undo',exact:true}).click()
    await page.getByText('books',{exact:true}).first().waitFor({state:'detached'})
    await page.getByRole('button',{name:'Redo',exact:true}).click()
    await page.getByLabel('Project name').fill('demo')
    await page.getByLabel('Deployment').selectOption('kubernetes')
    await page.getByLabel('slim',{exact:true}).check()
    await page.getByText('books',{exact:true}).first().waitFor()
    await page.getByText('Share URL').click()
    await page.reload()
    assert.equal(await page.getByLabel('Project name').inputValue(),'demo')
    const downloading=page.waitForEvent('download',{timeout:10000})
    await page.getByText('Download ZIP').click()
    await (await downloading).saveAs(work+'/project.zip')
    assert.deepEqual(errors,[])
    run('unzip',['-q','project.zip'],{cwd:work})
    const cwd=work+'/demo'
    assert(!fs.existsSync(cwd+'/.env'))
    assert(!fs.existsSync(cwd+'/modules/ai'))
    assert(JSON.parse(fs.readFileSync(cwd+'/ops/project-values.yaml')).workerEnabled)
    run('bin/initialize-profile',[],{cwd})
    assert.deepEqual(JSON.parse(run('bin/module',['plan'],{cwd})),['database','jobs'])
    run('bundle',['exec','ruby','-e',`
      require_relative "config/boot"
      RackApi.loader.eager_load
      abort unless RackApi.settings.jobs_enabled
      app=RackApi::Application.build(settings: RackApi.settings,logger: Logger.new(File::NULL))
      abort unless Rack::MockRequest.new(app).get("/health/live").status==200
    `],{cwd,env:{...process.env,RACK_ENV:'test',BUNDLE_WITH:'integrations',CLIENT_API_KEY:require('crypto').randomBytes(32).toString('hex'),DATABASE_URL:'postgres://localhost/sample'}})
    await page.goto('http://localhost/builder/#%7B%22secret%22%3A1%7D')
    await page.getByText('Invalid configuration').waitFor()
    console.log('Shared profile, ZIP, selected modules, Helm and application liveness verified')
  }finally{await browser.close();fs.rmSync(work,{recursive:true,force:true})}
}
check().catch(error=>{console.error(error.message);process.exitCode=1})
