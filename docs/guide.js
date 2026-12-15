const search = document.querySelector('#search')
const results = document.querySelector('#results')
search.addEventListener('input', () => {
  results.replaceChildren()
  const q = search.value.trim().toLowerCase()
  if (q.length < 2) return
  for (const [title,content] of Object.entries(window.guideIndex)) {
    const at = content.toLowerCase().indexOf(q)
    if (at < 0) continue
    const link = document.createElement('a')
    link.href = title + '.html'
    link.textContent = title + ' · ' + content.slice(Math.max(0,at-35),at+90)
    results.append(link,document.createElement('br'))
  }
  if (!results.childElementCount) results.textContent = 'No matching guides'
})
const steps = ['make platform','make platform-check','make generate-client platform-token','ruby examples/subscription.rb','python3 -B -m examples.jobs']
let current = 0
function show(){
  document.querySelector('#command').textContent = steps[current]
  document.querySelector('#position').textContent = (current+1)+' / '+steps.length
  document.querySelector('#next').disabled = current===steps.length-1
  document.querySelector('#previous').disabled = current===0
}
document.querySelector('#previous').onclick = ()=>{current--;show()}
document.querySelector('#next').onclick = ()=>{current++;show()}
show()
