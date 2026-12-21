const tabs = [...document.querySelectorAll('.filters button')];
const cards = [...document.querySelectorAll('.shot')];
const viewer = document.querySelector('#viewer');
const preview = viewer.querySelector('img');
let index = 0;

function select(tab) {
  for (const button of tabs) {
    const group = document.getElementById(button.getAttribute('aria-controls'));
    group.hidden = button !== tab;
    group.querySelector('.group-title').hidden = true;
    button.setAttribute('aria-pressed', String(button === tab));
  }
}

function show(i) {
  index = (i + cards.length) % cards.length;
  const card = cards[index];
  preview.src = card.href;
  preview.alt = card.querySelector('img').alt;
  viewer.querySelector('#caption').textContent = card.querySelector('h3').textContent;
  viewer.querySelector('#position').textContent = (index + 1) + ' / ' + cards.length;
}

select(tabs[0]);
document.querySelector('.filters').hidden = false;
for (const tab of tabs) tab.addEventListener('click', () => select(tab));
cards.forEach((card, i) => card.addEventListener('click', event => {
  if (!viewer.showModal || event.ctrlKey || event.metaKey || event.shiftKey) return;
  event.preventDefault();
  show(i);
  viewer.showModal();
}));
viewer.querySelector('#close').onclick = () => viewer.close();
viewer.querySelector('#prev').onclick = () => show(index - 1);
viewer.querySelector('#next').onclick = () => show(index + 1);
viewer.addEventListener('keydown', event => {
  if (event.key === 'ArrowRight') show(index + 1);
  if (event.key === 'ArrowLeft') show(index - 1);
});
viewer.addEventListener('click', event => {
  if (event.target === viewer) viewer.close();
});
