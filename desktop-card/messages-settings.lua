-- Settings for the messages card. Its size and font follow settings.lua.
-- Restart the widget after editing:  ~/.config/conky/desktop-card/start.sh
-- To add or change a mailbox for the counts, run mail-setup.sh in this folder.
return {
  show = true,              -- false hides the messages card
  refresh_minutes = 3,
  max_age_days = 30,        -- older unread mail is not counted
  gmail_primary_only = true, -- leave out promotions, social and so on

  -- Shown from left to right; a click opens the page in your browser.
  pages = {
    { id = "gmail",       name = "Gmail",       url = "https://mail.google.com/mail/u/0/#inbox", color = 0xF0705E },
    { id = "proton",      name = "Proton",      url = "https://mail.proton.me/u/0/inbox",        color = 0xC9A2F7 },
    { id = "marktplaats", name = "Marktplaats", url = "https://www.marktplaats.nl/messages",     color = 0xF5B942 },
    { id = "tweakers",    name = "Tweakers",    url = "https://tweakers.net/",                   color = 0x7FB0FF },
  },

  -- These two are counted through their notification mails: unread mail in
  -- your mailboxes with this text in the sender.
  marktplaats_from = "marktplaats",
  tweakers_from = "tweakers",
}
