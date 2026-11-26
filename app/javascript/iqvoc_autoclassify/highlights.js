// Links the marked matches in the analysed text with the result list:
// hovering either side highlights the other, clicking a match jumps to its
// concept in the list.
(function() {
  "use strict";

  var MARK = 'mark.hl[data-origins]'; // the legend's marks carry none
  var ITEM = '.auto-classify-result-item';

  function marksFor(origin) {
    return document.querySelectorAll('mark.hl[data-origins~="' + CSS.escape(origin) + '"]');
  }

  function itemFor(origin) {
    return document.querySelector(ITEM + '[data-origin="' + CSS.escape(origin) + '"]');
  }

  function originsOf(mark) {
    return (mark.dataset.origins || '').split(' ').filter(Boolean);
  }

  function toggle(elements, active) {
    elements.forEach(function(el) { el.classList.toggle('is-active', active); });
  }

  // fades out every match for which keep(mark) is false (active) or restores all
  function dimOthers(keep, active) {
    document.querySelectorAll(MARK).forEach(function(mark) {
      mark.classList.toggle('is-dimmed', active && !keep(mark));
    });
  }

  function setActive(target, active) {
    if(!target) { return; }

    var mark = target.closest(MARK);
    if(mark) {
      originsOf(mark).forEach(function(origin) {
        toggle([itemFor(origin)].filter(Boolean), active);
      });
      toggle([mark], active);
      return;
    }

    var item = target.closest(ITEM);
    if(item) {
      toggle([item], active);
      toggle(marksFor(item.dataset.origin), active);
      dimOthers(function(mark) { return originsOf(mark).indexOf(item.dataset.origin) !== -1; }, active);
    }
  }

  // the legend's checkboxes switch the matches of a label type on and off
  function applyVisibility() {
    var hidden = [];
    document.querySelectorAll('.hl-legend [data-type]').forEach(function(entry) {
      if(!entry.querySelector('input').checked) { hidden.push(entry.dataset.type); }
    });

    document.querySelectorAll(MARK).forEach(function(mark) {
      var types = (mark.dataset.types || '').split(' ');
      var visible = types.some(function(type) { return hidden.indexOf(type) === -1; });
      mark.classList.toggle('is-hidden', !visible);
    });
  }

  document.addEventListener('change', function(ev) {
    if(ev.target.closest('.hl-legend')) { applyVisibility(); }
  });

  // hovering a legend entry shows only the matches of that label type
  function focusType(target, active) {
    var entry = target.closest('.hl-legend [data-type]');
    if(!entry) { return; }

    dimOthers(function(mark) {
      return (mark.dataset.types || '').split(' ').indexOf(entry.dataset.type) !== -1;
    }, active);
  }

  document.addEventListener('mouseover', function(ev) {
    setActive(ev.target, true);
    focusType(ev.target, true);
  });
  document.addEventListener('mouseout', function(ev) {
    setActive(ev.target, false);
    focusType(ev.target, false);
  });

  document.addEventListener('click', function(ev) {
    var mark = ev.target.closest(MARK);
    if(mark) {
      var item = itemFor(originsOf(mark)[0]);
      if(!item) { return; }

      var collapsed = item.closest('.collapse');
      if(collapsed) { collapsed.classList.add('show'); }
      item.scrollIntoView({ behavior: 'smooth', block: 'center' });
      return;
    }

    var li = ev.target.closest(ITEM);
    if(li && !ev.target.closest('a, button')) {
      var first = marksFor(li.dataset.origin)[0];
      if(first) { first.scrollIntoView({ behavior: 'smooth', block: 'center' }); }
    }
  });
})();
