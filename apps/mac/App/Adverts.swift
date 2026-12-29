import WebKit

/// Google's own pages keep asking the user to switch to its browser. Those notices are taken away. The page about that
/// browser itself is left as it is, for whoever goes there to get it.
enum Adverts {
    static func install(into controller: WKUserContentController) {
        guard Settings.hidesChromeAdverts else { return }
        controller.addUserScript(WKUserScript(source: script(), injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .world(name: "adverts")))
    }

    /// Where Google puts them. Checks give their own.
    static var sites = #"(^|\.)(google\.com|google\.[a-z]{2}|google\.com?\.[a-z]{2}|youtube\.com)$"#
    /// Where the notices of its account bar come from, in a frame of their own.
    static var notices = "https://ogs.google.com"

    /// An advert is known by where it leads: the page about the browser, with a mark of which campaign it is from. A
    /// plain link there, such as a search result, is left alone.
    static func script() -> String {
        """
        (() => {
          if (!new RegExp(String.raw`\(sites)`).test(location.hostname) || location.pathname.startsWith('/chrome')) return
          const advert = 'a[href*="google.com/chrome/"][href*="utm_"]'
          if (location.origin === '\(notices)' && window !== top) {
            // The frame is the notice. Only the page around it can take it away.
            new MutationObserver((_, watching) => {
              if (!document.querySelector(advert)) return
              watching.disconnect()
              parent.postMessage('get-the-other-browser', '*')
            }).observe(document, { childList: true, subtree: true })
            return
          }
          const hidden = 'data-advert'
          const style = document.createElement('style')
          style.textContent = `[${hidden}], [role="dialog"]:has(${advert}), [role="alertdialog"]:has(${advert}) { display: none !important }`
          document.documentElement.append(style)
          addEventListener('message', e => {
            if (e.origin !== '\(notices)' || e.data !== 'get-the-other-browser') return
            const frame = [...document.querySelectorAll('iframe')].find(one => one.contentWindow === e.source)
            if (!frame) return
            // The box around the frame goes with it, unless that is the whole page.
            const box = frame.parentElement
            ;(box === document.body || box === document.documentElement ? frame : box).setAttribute(hidden, '')
          })
        })()
        """
    }
}
