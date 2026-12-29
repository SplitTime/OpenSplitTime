OpenSplitTime
================

OpenSplitTime is a site for endurance athletes, fans and families, race directors, volunteers, support crews, and data geeks. Our purpose is simple: to make it easy to collect endurance event data, play with it, plan with it, safely archive it, and never worry about it again.

The site is built and maintained by OpenSplitTime Company, a Colorado nonprofit corporation. If you find the website useful, motivating, entertaining, or strangely beautiful, please consider making a small [donation](https://www.opensplittime.org/donations) to help us keep the doors open. OpenSplitTime Company is registered with the U.S. Internal Revenue Service as a 501(c)(3) charitable organization. Your donations are probably tax deductible (but if you have any question you should ask your tax advisor about that stuff).

Our software engine is open source. If you have a suggestion for the site, or you are a software engineer and would like to help with development, or if you are a race director or data geek and would like to be a beta tester, please [contact us](mailto:mark@opensplittime.org) and let's talk.

OpenSplitTime is developed and maintained by endurance athletes for endurance athletes.

Ruby on Rails
-------------

This application requires:

- Ruby 4.0
- Rails 8.1

Learn more about [Installing Rails](https://gorails.com/setup/osx/10.12-sierra).

Documentation
-------------

Full documentation for OpenSplitTime is available at [docs.opensplittime.org](https://docs.opensplittime.org).

The documentation includes:
- Getting started guides for race directors
- Event management workflows
- API documentation
- OST Remote setup instructions
- User information and FAQs

For developers wanting to run the documentation site locally or contribute to the documentation, see the [docs README](docs/README.md).

Developer documentation lives in the repository rather than on the docs site:
- [OPERATIONS.md](OPERATIONS.md): running production (Hatchbox, Cloudflare, the load balancer), provisioning servers and diagnosing outages.
- [MCP.md](MCP.md): the MCP server at `/mcp`, which lets AI assistants help administrators (for now, reviewing duplicate people). It covers connecting through OAuth or a personal API token, what the tools may return, and how to add a tool.
- [CLAUDE.md](CLAUDE.md) (also [AGENTS.md](AGENTS.md)): guidance for coding assistants working in this repository.

Getting Started
---------------
### Setup Local Environment

**Homebrew (MacOS)**
1. Install [Homebrew](http://brew.sh/).

**Ruby**

1. Clone the repository to your local machine by [forking the repo](https://help.github.com/articles/fork-a-repo/)
2. Install [asdf](https://asdf-vm.com/):

> ### Using Homebrew on MacOS
> - Install Homebrew http://brew.sh/
> - `$ brew update`
> - `$ brew install asdf`

> ### Using Debian/Ubuntu
> - Install Ruby build dependencies `$ sudo apt install autoconf bison build-essential libssl-dev libyaml-dev libreadline6-dev zlib1g-dev libncurses5-dev libffi-dev libgdbm-dev`
> - Download the latest `asdf` binary for your platform from the [asdf releases page](https://github.com/asdf-vm/asdf/releases) and extract it to a directory on your `$PATH` (e.g. `/usr/local/bin`)

3. Add the asdf shims directory to your path by adding this line to your shell config (`~/.zshrc` or `~/.bashrc`), then restart your terminal:

> `export PATH="${ASDF_DATA_DIR:-$HOME/.asdf}/shims:$PATH"`

For any questions around setting up asdf see the [asdf getting started guide](https://asdf-vm.com/guide/getting-started.html).

4. `$ cd` into your local `OpenSplitTime` directory
5. `$ asdf plugin add ruby`
6. `$ asdf install ruby` This installs the Ruby version specified in the project's `.tool-versions` file

**Rails, Gems, Databases**

1. `$ gem install bundler` You should not need to `sudo` this. If it says "permission denied", asdf is not set up correctly (make sure the shims directory is on your `$PATH` and `which ruby` points to a shim)
2. Install Postgres and libvips, which the app uses to process images

> ### Using Homebrew on MacOS
> `$ brew install postgres vips`

> ### Using Debian/Ubuntu
>  - `$ sudo apt install postgresql libpq-dev libvips42`
>  - Setup your user (same as login) `$ sudo -u postgres createuser --interactive`

3. `$ bundle install`

*if running into weird errors first try `$ asdf reshim ruby` and restart your terminal*

**Javascript Runtime + Yarn**

1. Install Node.js v24 (LTS). We recommend using asdf, which reads the version from the project's `.tool-versions` file:
- `$ asdf plugin add nodejs`
- `$ asdf install nodejs` (run from your local `OpenSplitTime` directory)

Otherwise:
- Using MacOS: You can download the package installer from nodejs.org.
- Using Debian/Ubuntu: `wget -qO- https://deb.nodesource.com/setup_24.x | sudo -E bash - && sudo apt-get install -y nodejs`

2. Install Yarn

After ensuring you're using the right version of Node.js (with `node --version`): `npm install -g yarn`

3. `$ yarn install` to install the JavaScript packages

**Database**

1. Start your local DB `$ brew services restart postgres` or run the Postgres App
2. `$ rails db:setup` to create the database
3. `$ rails db:from_fixtures` to load seed data from test fixtures files
4. `$ bin/dev` to build the JavaScript and CSS and start the server and background jobs
5. Type `localhost:3000` in a browser

*Test Users*

After you setup/seed your database, you should have four test users:
```
| Role  | Email                  | Password |
| ----- | ---------------------- | -------- |
| admin | user@example.com       | password |
| user  | thirduser@example.com  | password |
| user  | fourthuser@example.com | password |
| user  | fifthuser@example.com  | password |
```

**Solid Queue**

OpenSplitTime uses Solid Queue for background jobs. Solid Queue is database-backed, so no additional services are needed beyond PostgreSQL. Jobs will be processed automatically when you start the server with `bin/dev`.

**Chrome**

The browser specs need Chrome or Chromium. ChromeDriver isn't needed. If the specs can't find your browser, set `BROWSER_PATH` to its location.

**Running the tests**

Run specs with `bin/rspec`. To run the whole suite faster, split it across several processes. Each process needs a database of its own, so create them first, and again whenever the schema changes:

```bash
$ bin/rails "parallel:setup[4]"
$ bundle exec parallel_rspec -n 4
```

Each run records how long every spec file took, in `tmp/parallel_runtime_rspec.log`, and the next run uses that to give each process an equal share.

**Continuous Integration**

Github Actions is used to ensure tests are passing. The status of your branch will be indicated in github. 
Please ensure your branch is passing before making a pull request.

**Fontawesome 6**

OpenSplitTime uses Fontawesome 6 Pro for icons. Fontawesome icons are self-hosted. CSS is found in the repository at 
`app/assets/stylesheets/vendor/fontawesome`, and the font files are found at `app/assets/fonts` (all fonts beginning with `fa-` 
are Fontawesome fonts).

To update Fontawesome, you will need credentials. Contact the repository maintainers to obtain credentials. Select the OpenSplitTime Kit and add the 
needed icons from the "Solid," "Regular," or "Brands" collections using the Kit update tool, then download the kit. 

Copy only the following files from the downloaded kit:

```
scss/_variables.scss -> app/assets/stylesheets/vendor/fontawesome/_variables.scss
webfonts/*.* -> app/assets/fonts
```

If you need to add icons from another collection (such as "Light"), you will need to add the corresponding stylesheet (such as `light.scss`) to the
`app/assets/stylesheets/vendor/fontawesome` directory and `@include` that stylesheet from the `app/assets/stylesheets/application.bootstrap.scss` file.

In addition, note that the new css file (`light.scss` in our example) will have an incorrect URL for the font files. You will need to edit the URL to
match the URLs used in the other Fontawesome stylesheets.

Hosting & Deployment
-------------------------

OpenSplitTime is hosted on [Digital Ocean](https://www.digitalocean.com/) and deployed via [Hatchbox](https://www.hatchbox.io/).

| Environment | URL                                      |
| ----------- | ---------------------------------------- |
| Production  | https://www.opensplittime.org            |
| Staging     | https://staging.opensplittime.org        |

The infrastructure includes Digital Ocean droplets for web and worker processes, and a Digital Ocean managed PostgreSQL database. Deployments are managed through the Hatchbox dashboard.

Operational procedures — load-balancer health checks, new-server provisioning, and diagnosing an outage — are documented in [OPERATIONS.md](OPERATIONS.md).

Email
-------------------------

OpenSplitTime uses [Mailgun](https://www.mailgun.com/) for transactional email delivery via their API (not SMTP). Email events (delivered, opened, bounced, etc.) are tracked via Mailgun webhooks.

**Configuration**

The following credentials are required in Rails encrypted credentials (`bin/rails credentials:edit`):

```yaml
mailgun:
  api_key: <your-mailgun-api-key>
  domain: <your-verified-mailgun-domain>
  webhook_signing_key: <your-mailgun-webhook-signing-key>
```

The webhook signing key can be found in the Mailgun dashboard under Settings > API Keys > Webhook Signing Key.

**Webhook endpoint:** `POST /webhooks/mailgun_events`

Configure this URL in the Mailgun dashboard under Sending > Webhooks. If using Cloudflare, ensure Bot Fight Mode is disabled or an exception rule is in place, as it will block Mailgun's webhook requests.

**Architecture**

Email events use single-table inheritance (STI) with `Analytics::EmailEvent` as the base model:

- `Analytics::MailgunEvent` -- current provider, with alias mappings for Mailgun field names
- `Analytics::SendgridEvent` -- legacy provider (model retained for historical data)

Events are viewable in the admin interface at `/madmin/analytics/email_events`.

Starting the Server
-------------------------

To start the development server and workers, and to compile JavaScript and CSS files (and start watchers that will recompile them as they change), 
navigate to the OpenSplitTime directory and type:
```
$ bin/dev
```

Support
-------------------------

Still having issues setting up your local environment?
Create an [issue](https://github.com/SplitTime/OpenSplitTime/issues/new) with label `support` and we will try and help as best we can!

Contributing
-------------

We love Issues but we love Pull Requests more! If you want to change something or add something feel free to do so. If you don't have enough time or skills start an issue. Below are some loose guidelines for contributing.

### Pull Requests

Writing code for something is the fastest way to get feedback. It doesn't matter if the code is a work in progress or just a spike of an idea we'd love to see it. Testing is critical to our long-term success, so code submissions must include tests covering all critical logic. :heart:

### Issues

Be detailed. The only person who knows the bug you are experiencing or feature that you want is you! So please be as detailed as possible. Include labels like `bug` or `enhancement` and you know the saying a picture is worth a thousand words. So if you can grab a screenshot or gif of the behavior even better!


Credits
-------

This application was originally generated back in 2015 with the [rails_apps_composer](https://github.com/RailsApps/rails_apps_composer) gem
provided by the [RailsApps Project](http://railsapps.github.io/).

Rails Composer is supported by developers who purchase the RailsApps tutorials.

License
-------

[The MIT License](https://github.com/SplitTime/OpenSplitTime/blob/master/LICENSE)

Copyright
---------

Copyright (c) 2015-2026 OpenSplitTime Company. See license for details.
