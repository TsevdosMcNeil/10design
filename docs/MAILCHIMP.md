# Mailchimp

> **Every copy of the site has its own Mailchimp settings. Change them in the Control Panel of the copy you want to change, then run the [check command](#check-the-configuration) there.**

The settings are saved in `resources/forms/newsletter.yaml`. `deploy.py` never uploads `/resources/forms/`, so a change made locally **does not reach production**, and a deploy does not overwrite production's settings.

| Copy | Control Panel |
|---|---|
| Local | https://10design.localhost:8464/cp/forms/newsletter/edit |
| Production | https://10design.co/cp/forms/newsletter/edit |

## Plugin

**[Statamic Mailchimp](https://statamic.com/addons/rad-pack/mailchimp)** (v5.3.2)

### Installation

You can install this package via composer using:

```bash
composer require statamic-rad-pack/mailchimp
```

The package will automatically register itself.

### Configuration

Set your Mailchimp API Key in the Laravel `.env` file of each copy of the site.
You can get it from: https://admin.mailchimp.com/account/api-key-popup/ and create a new key.

```bash
MAILCHIMP_API_KEY=your-key-here
```

Never commit the key to the repository.

After changing the key, refresh the cached configuration from the app folder:

```bash
# Without Docker
sudo -u www-data php artisan optimize:clear
sudo -u www-data php artisan optimize

# With Docker
docker compose exec -u www-data statamic php artisan optimize:clear
docker compose exec -u www-data statamic php artisan optimize     # servers only, not local
```

Then run the [check command](#check-the-configuration). If it lists the audiences, the key works.

#### New users

You can also manage if new Statamic users are added to an audience, using the dedicated settings view in the Control Panel. This is separate from the newsletter form:

- Local: https://10design.localhost:8464/cp/mailchimp/config#users
- Production: https://10design.co/cp/mailchimp/config#users

### Usage

Create your Statamic forms as usual. When editing the form you'll see a *"Mailchimp Integration"* section where you can configure if and how that form integrates with your Mailchimp account.

Don't forget to add the consent field to your blueprint. In the newsletter form its handle is `consent`.

## Audiences

| Audience | ID | Use |
|---|---|---|
| **10 Design Marketing** | `610a5225de` | **Newsletter form (current)** |
| 10 Design Newsletter | `acd5873867` | Previous audience |
| BD Teaser Tests | `bb1f26f620` | Not used by the form |

None of them had required fields on 2026-12-22, so the form only needs to send the email address.

## Set up the newsletter form

1. Open the Control Panel **of the copy you want to change** (see the table above).
2. Go to **Forms > Newsletter > Edit** and find **Mailchimp Integration**.
3. Set these values and save:

| Setting | Value | Notes |
|---|---|---|
| Enabled | On | |
| Email Field | `newsletter_email` | Must be the form's email field. `email` does not exist in this form, and signups would fail |
| Interests Field | *(empty)* | Only for Mailchimp groups. Never put the email field here |
| Audience ID | 10 Design Marketing | |
| Tag | `Website Signup` | |
| Disable Opt In? | On | See below |
| Check Consent? | On | Without a ticked consent box, nothing is sent to Mailchimp |
| Consent Field | `consent` | |
| Merge Fields | *(empty)* | Only needed to send more data, such as a name |

4. Run the [check command](#check-the-configuration) on that copy.
5. [Test the form](#test-the-form).

The resulting `resources/forms/newsletter.yaml`:

```yaml
mailchimp:
  enabled: true
  settings:
    primary_email_field: newsletter_email
    audience_id: 610a5225de
    tag: 'Website Signup'
    disable_opt_in: true
    check_consent: true
    consent_field: consent
title: Newsletter
```

### Disable Opt In?

- **On (current):** the contact is subscribed immediately, with no confirmation email.
- **Off:** the contact stays *pending* until they click the link in Mailchimp's confirmation email, so a test signup can look as if it never arrived.

## Check the configuration

This command shows the form's settings, all the audiences and their fields. It only reads data. Run it on the copy you want to check.

**Server without Docker** (old droplet):

```bash
cd /data/webs/10Design

sudo -u www-data env HOME=/tmp php artisan tinker --execute='$s = Statamic\Facades\Form::find("newsletter")->get("mailchimp")["settings"]; $m = app(DrewM\MailChimp\MailChimp::class); dump($s); foreach ($m->get("lists", ["count" => 100])["lists"] as $l) { echo "\n", $l["id"], "  ", $l["name"], $l["id"] === $s["audience_id"] ? "  <== FORM USES THIS" : "", "\n"; foreach ($m->get("lists/{$l["id"]}/merge-fields", ["count" => 100])["merge_fields"] as $f) echo "   ", $f["tag"], $f["required"] ? "  REQUIRED" : "", "\n"; }'
```

**Docker** (local, and the new droplet):

```bash
cd ~/Dockers/10design          # local
# cd /srv/docker/10design      # new droplet

docker compose exec -u www-data -e HOME=/tmp statamic php artisan tinker --execute='$s = Statamic\Facades\Form::find("newsletter")->get("mailchimp")["settings"]; $m = app(DrewM\MailChimp\MailChimp::class); dump($s); foreach ($m->get("lists", ["count" => 100])["lists"] as $l) { echo "\n", $l["id"], "  ", $l["name"], $l["id"] === $s["audience_id"] ? "  <== FORM USES THIS" : "", "\n"; foreach ($m->get("lists/{$l["id"]}/merge-fields", ["count" => 100])["merge_fields"] as $f) echo "   ", $f["tag"], $f["required"] ? "  REQUIRED" : "", "\n"; }'
```

Correct output:

```text
array:6 [
  "primary_email_field" => "newsletter_email"
  "audience_id" => "610a5225de"
  "tag" => "Website Signup"
  "disable_opt_in" => true
  "check_consent" => true
  "consent_field" => "consent"
]

610a5225de  10 Design Marketing  <== FORM USES THIS
   ADDRESS
   FNAME
   ...
```

Check that:

- `<== FORM USES THIS` is next to the right audience.
- `primary_email_field` is `newsletter_email`.
- No field of that audience says `REQUIRED`. If one does, see [Troubleshooting](#troubleshooting).

## Test the form

1. Submit the form with an email address that is **not in any audience yet**, and tick the consent box.
2. In Mailchimp, check that the contact is in the right audience with the `Website Signup` tag.
3. Delete the test contact.

- **The success message is not proof.** The form shows it even when Mailchimp rejects the signup.
- **Local tests are real.** If the local `.env` has the live API key, they add contacts to the real audience.

## Troubleshooting

Look for failed signups in the log, from the Laravel app folder (`/data/webs/10Design`, or `statamic/` in the Docker project):

```bash
grep -hE "ERROR: [0-9]{3}: |Subscriber::email" storage/logs/laravel*.log | grep -vi apikey | cut -c1-300 | tail -20
```

> **Warning:** add-on v5.3.2 writes the Mailchimp API key to `laravel.log` when a signup fails. Remove it before sharing a log. This is fixed in v6.3.0, which needs Statamic 6.

| Problem | Likely cause | Fix |
|---|---|---|
| Contacts go to the wrong audience | The setting was changed in another copy of the site | Run the check command on the copy that receives the signups, and fix it in that Control Panel |
| Success message, but no contact | Consent not ticked, contact pending confirmation, or Mailchimp rejected it | Tick consent, check *Disable Opt In?*, then check the log |
| Log: `400` with a merge fields error | The audience has a required field that the form doesn't send | Make it optional in Mailchimp, or add the field to the form and map it in **Merge Fields** |
| Log: `Subscriber::email() ... null returned` | Wrong **Email Field** | Set it to `newsletter_email` |
| The audience list is empty | Missing or invalid API key | Check `MAILCHIMP_API_KEY` |

## Moving to a new server

Changes made in the old server's Control Panel after the files were copied are missing on the new one. **Before switching the DNS**, run the check command on the new server and correct its settings if needed.
