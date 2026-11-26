// Shows the details of a result's score (.result-details, rendered next to it)
// as a bootstrap popover while the result is hovered.
import { Popover } from 'bootstrap';

(function() {
  "use strict";

  function init() {
    document.querySelectorAll('.auto-classify-result-item').forEach(function(item) {
      var details = item.querySelector(':scope > .result-details');
      // the badge, not the list item: that spans the whole column
      var badge = item.querySelector(':scope > .auto-classify-result');
      if(!details || !badge) { return; }

      new Popover(badge, {
        trigger: 'hover',
        placement: 'bottom',
        fallbackPlacements: ['top'],
        container: 'body', // not clipped by the result list
        html: true,
        sanitize: false, // our own markup, rendered by the server
        customClass: 'result-popover',
        delay: { show: 300, hide: 0 }, // does not flicker while passing over the list
        content: function() { return details.cloneNode(true); }
      });
    });
  }

  if(document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
